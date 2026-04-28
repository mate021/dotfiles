#!/usr/bin/env bash
# install-hu-se-xkb.sh
# Installs the Hungarian-Swedish hybrid XKB keyboard layout system-wide.
# Safe to re-run (idempotent).

set -euo pipefail

LAYOUT_DIR="/usr/share/X11/xkb/symbols/custom"
LAYOUT_FILE="$LAYOUT_DIR/hu-se"
EVDEV_XML="/usr/share/X11/xkb/rules/evdev.xml"
XKB_CACHE="/var/lib/xkb"

# --- 1. Layout fájl telepítése ---

echo ">> Creating layout directory..."
sudo mkdir -p "$LAYOUT_DIR"

echo ">> Writing layout file..."
sudo tee "$LAYOUT_FILE" > /dev/null << 'EOF'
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
EOF

echo "   Layout written to $LAYOUT_FILE"

# --- 2. evdev.xml regisztráció ---

if grep -q "custom/hu-se" "$EVDEV_XML"; then
    echo ">> evdev.xml already contains custom/hu-se, skipping patch."
else
    echo ">> Patching evdev.xml..."
    sudo sed -i 's|<layoutList>|<layoutList>\n\
    <layout>\n\
      <configItem>\n\
        <name>custom/hu-se</name>\n\
        <shortDescription>hu-se</shortDescription>\n\
        <description>Hungarian (Swedish variant)</description>\n\
        <languageList>\n\
          <iso639Id>hun</iso639Id>\n\
        </languageList>\n\
      </configItem>\n\
      <variantList/>\n\
    </layout>|' "$EVDEV_XML"
    echo "   evdev.xml patched."
fi

# --- 3. XKB cache törlése ---

if [ -d "$XKB_CACHE" ]; then
    echo ">> Clearing XKB cache..."
    sudo rm -rf "${XKB_CACHE:?}"/*
else
    echo ">> XKB cache directory not found, skipping (normal on Fedora 43+)."
fi

# --- 4. Kész ---

echo ""
echo "Done. Next steps:"
echo "  1. Activate in GNOME Settings → Keyboard → Input Sources → add 'Hungarian (Swedish variant)'"
echo "  OR run:"
echo "     gsettings set org.gnome.desktop.input-sources sources \"[('xkb', 'custom/hu-se')]\""
echo "  2. Log out and back in to apply."