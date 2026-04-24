# Custom Hungarian–Swedish XKB Layout — How-To Guide

## Overview

Ez a guide leírja, hogyan hozd létre és állítsd be a `hu-se` egyéni billentyűzet layoutot
egy friss Fedora telepítésen. A megoldás **system-level**, azaz
`/usr/share/X11/xkb/` alá kerül, és GNOME Wayland alatt is működik.

**Amit ez a layout csinál:**

| Kombináció       | Karakter |
|------------------|----------|
| `AltGr + a`      | ä        |
| `AltGr + Shift + a` | Ä     |
| `AltGr + o`      | å        |
| `AltGr + Shift + o` | Å     |

Alap: standard magyar layout (`hu(basic)`) + svéd karakterek AltGr-en.

---

## 1. Layout fájl létrehozása

```bash
sudo mkdir -p /usr/share/X11/xkb/symbols/custom
sudo nano /usr/share/X11/xkb/symbols/custom/hu-se
```

**Tartalom:**

```xkb
// Swedish-Hungarian hybrid keyboard layout
// Based on hu(basic) with Swedish characters on AltGr

default partial alphanumeric_keys
xkb_symbols "basic" {

    include "hu(basic)"
    name[Group1]="Hungarian (Swedish variant)";

    // AltGr+a = ä,  AltGr+Shift+a = Ä
    key <AC01> { [ a, A, adiaeresis, Adiaeresis ] };

    // AltGr+o = å,  AltGr+Shift+o = Å
    key <AD09> { [ o, O, aring, Aring ] };
};
```

**Mentés:** `Ctrl+O`, `Enter`, `Ctrl+X`

---

## 2. Regisztráció az evdev.xml-ben

Az XKB rendszernek tudnia kell, hogy létezik ez a layout — különben GNOME nem látja.

```bash
sudo nano /usr/share/X11/xkb/rules/evdev.xml
```

Keresd meg a `<layoutList>` nyitó taget (vagy bármely meglévő `<layout>` blokkot),
és **előtte** szúrd be ezt a blokkot:

```xml
<layout>
  <configItem>
    <name>custom/hu-se</name>
    <shortDescription>hu-se</shortDescription>
    <description>Hungarian (Swedish variant)</description>
    <languageList>
      <iso639Id>hun</iso639Id>
    </languageList>
  </configItem>
  <variantList/>
</layout>
```

**Mentés:** `Ctrl+O`, `Enter`, `Ctrl+X`

---

## 3. XKB cache törlése

A rendszer cache-eli a lefordított layoutokat. Ha nem törlöd, az új layout nem érvényesül.

```bash
sudo rm -rf /var/lib/xkb/*
```

> **Visszavonás:** A cache automatikusan újraépül következő X/Wayland session-kor —
> nincs mit visszavonni, csak törlés van.

---

## 4. Layout aktiválása

A GNOME GUI-ban: **Settings → Keyboard → Input Sources → +** → keress rá `Hungarian (Swedish variant)` névre.

Vagy parancssorból:

```bash
gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'custom/hu-se')]"
```

> Ha több layoutot szeretnél egyszerre (pl. hu-se + en), GUI-ban add hozzá,
> ne cseréld le a meglévőt.

---

## 5. Ellenőrzés

```bash
# Aktív layout lekérdezése
gsettings get org.gnome.desktop.input-sources sources

# XKB query (X11 esetén; Wayland alatt korlátozott)
setxkbmap -query

# Billentyű tesztelése terminálban
# Nyomd meg AltGr+a → ä-t kell látnod
```

---

## Dotfile / migráció

A két fájl, amit menteni kell új telepítéshez:

```
/usr/share/X11/xkb/symbols/custom/hu-se   ← a layout maga
/usr/share/X11/xkb/rules/evdev.xml        ← regisztráció (csak a hozzáadott blokk)
```

**Ajánlott megközelítés dotfile repo-ban:**

```
dotfiles/
└── xkb/
    ├── hu-se                  ← szimplán a layout fájl
    ├── evdev-patch.xml        ← csak az <layout> blokk (nem a teljes evdev.xml)
    └── install.sh             ← telepítő script
```

**Példa `install.sh`:**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Layout fájl másolása
sudo mkdir -p /usr/share/X11/xkb/symbols/custom
sudo cp "$SCRIPT_DIR/hu-se" /usr/share/X11/xkb/symbols/custom/hu-se

# 2. evdev.xml patch (csak ha még nincs benne)
if ! grep -q "custom/hu-se" /usr/share/X11/xkb/rules/evdev.xml; then
    sudo sed -i 's|<layoutList>|<layoutList>\n'"$(cat "$SCRIPT_DIR/evdev-patch.xml" | tr '\n' '§' | sed 's|§|\\n|g')"'|' \
        /usr/share/X11/xkb/rules/evdev.xml
    echo "evdev.xml patched."
else
    echo "evdev.xml already contains custom/hu-se, skipping."
fi

# 3. Cache törlés
sudo rm -rf /var/lib/xkb/*

echo "Done. Activate layout in GNOME Settings → Keyboard."
```

> **Megjegyzés a sed patch-ről:** Az `evdev.xml` disztribúciónként változhat,
> ezért biztonságosabb kézzel beileszteni az XML blokkot, mint automatizálni —
> kivéve ha pontosan tudod, mire számíthatsz. A script a `<layoutList>` tag után szúrja be.

---

## Gyors összefoglaló (copy-paste sorrend)

```bash
# 1. Layout fájl
sudo mkdir -p /usr/share/X11/xkb/symbols/custom
sudo cp hu-se /usr/share/X11/xkb/symbols/custom/hu-se

# 2. evdev.xml szerkesztés (manuálisan)
sudo nano /usr/share/X11/xkb/rules/evdev.xml

# 3. Cache törlés
sudo rm -rf /var/lib/xkb/*

# 4. GNOME-ban aktiválás (GUI vagy gsettings)
```
