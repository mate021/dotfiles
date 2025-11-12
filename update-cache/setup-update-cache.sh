#!/bin/bash
# Setup script for update cache system
# Creates all necessary files, scripts, and systemd units

set -e  # Exit on any error

echo "=== Update Cache System Setup ==="
echo

# Check if running as root for system files
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)"
    exit 1
fi

# Get the actual user (not root when using sudo)
ACTUAL_USER="${SUDO_USER:-$USER}"
ACTUAL_HOME=$(eval echo ~$ACTUAL_USER)

echo "Creating system update checker script..."

# Create the update checker script
cat > /usr/local/bin/update-check-cache << 'EOF'
#!/bin/bash
# Updates cache of available package updates
# Run by systemd timer

CACHE_DIR="/var/cache/update-counts"
mkdir -p "$CACHE_DIR"

# RPM updates (dnf) - refresh metadata first
dnf makecache --refresh -q 2>/dev/null

# Capture dnf check-update output (ignore exit code 100)
DNF_OUTPUT=$(dnf check-update -q 2>/dev/null || true)

# Count package lines
DNF_COUNT=$(echo "$DNF_OUTPUT" | grep -E '^\S+\.\S+\s+' | wc -l)
echo "$DNF_COUNT" > "$CACHE_DIR/dnf-count"

# Flatpak updates - also refresh
if command -v flatpak &>/dev/null; then
    flatpak update --appstream -y 2>/dev/null
    FLATPAK_COUNT=$(flatpak remote-ls --updates 2>/dev/null | wc -l)
    echo "$FLATPAK_COUNT" > "$CACHE_DIR/flatpak-count"
else
    echo "0" > "$CACHE_DIR/flatpak-count"
fi

# Store timestamp
date +%s > "$CACHE_DIR/last-check"

# Make cache world-readable
chmod 644 "$CACHE_DIR"/*
EOF

chmod +x /usr/local/bin/update-check-cache
echo "Created /usr/local/bin/update-check-cache"

echo
echo "Creating cache directory..."

# PRE-CREATE the cache directory for systemd mount namespace
mkdir -p /var/cache/update-counts
chmod 755 /var/cache/update-counts
echo "Created /var/cache/update-counts"

echo
echo "Creating systemd service..."

# Create the systemd service
cat > /etc/systemd/system/update-check-cache.service << 'EOF'
[Unit]
Description=Cache available system updates count
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/update-check-cache
StandardOutput=journal
StandardError=journal

# Security hardening
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/cache/update-counts

[Install]
WantedBy=multi-user.target
EOF

echo "Created /etc/systemd/system/update-check-cache.service"

echo
echo "Creating systemd timer..."

# Create the systemd timer
cat > /etc/systemd/system/update-check-cache.timer << 'EOF'
[Unit]
Description=Check for system updates periodically
Requires=update-check-cache.service

[Timer]
# Run 10 seconds after boot
OnBootSec=10sec
# Then every 2 hours after last activation
OnUnitActiveSec=2h
# Persist timer state across reboots
Persistent=true

[Install]
WantedBy=timers.target
EOF

echo "Created /etc/systemd/system/update-check-cache.timer"

echo
echo "Creating user read script..."

# Create user's local bin directory if it doesn't exist
sudo -u "$ACTUAL_USER" mkdir -p "$ACTUAL_HOME/.local/bin"

# Create the reader script
cat > "$ACTUAL_HOME/.local/bin/read-update-cache" << 'EOF'
#!/bin/bash
# Fast reader for cached update counts

CACHE_DIR="/var/cache/update-counts"

# Check if cache exists
if [[ ! -d "$CACHE_DIR" ]]; then
    echo "? (cache not initialized)"
    exit 0
fi

# Read counts (with fallback)
DNF_COUNT=$(cat "$CACHE_DIR/dnf-count" 2>/dev/null || echo "0")
FLATPAK_COUNT=$(cat "$CACHE_DIR/flatpak-count" 2>/dev/null || echo "0")

# Calculate cache age
if [[ -f "$CACHE_DIR/last-check" ]]; then
    LAST_CHECK=$(cat "$CACHE_DIR/last-check")
    AGE=$(( $(date +%s) - LAST_CHECK ))
    
    # Warn if cache is older than 24 hours
    if [[ $AGE -gt 86400 ]]; then
        echo "Updates ready for $DNF_COUNT (rpm), $FLATPAK_COUNT (flatpak) [stale cache]"
        exit 0
    fi
fi

# Display counts
if [[ "$DNF_COUNT" == "0" ]] && [[ "$FLATPAK_COUNT" == "0" ]]; then
    echo "System up-to-date"
else
    echo "Updates ready for $DNF_COUNT (rpm), $FLATPAK_COUNT (flatpak)"
fi
EOF

chown "$ACTUAL_USER:$ACTUAL_USER" "$ACTUAL_HOME/.local/bin/read-update-cache"
chmod +x "$ACTUAL_HOME/.local/bin/read-update-cache"
echo "Created $ACTUAL_HOME/.local/bin/read-update-cache"

echo
echo "Reloading systemd daemon..."
systemctl daemon-reload

echo
echo "Enabling and starting timer..."
systemctl enable update-check-cache.timer
systemctl start update-check-cache.timer

echo
echo "Running initial update check..."
systemctl start update-check-cache.service

# Wait a moment for the service to complete
sleep 3

echo
echo "Setup complete!"
echo
echo "=== Verification ==="
echo
echo "Timer status:"
systemctl status update-check-cache.timer --no-pager -l
echo
echo "Next scheduled run:"
systemctl list-timers update-check-cache.timer --no-pager
echo
echo "Cache contents:"
ls -lh /var/cache/update-counts/ 2>/dev/null || echo "Cache directory not yet created"
if [[ -f /var/cache/update-counts/dnf-count ]]; then
    echo "  DNF updates: $(cat /var/cache/update-counts/dnf-count)"
fi
if [[ -f /var/cache/update-counts/flatpak-count ]]; then
    echo "  Flatpak updates: $(cat /var/cache/update-counts/flatpak-count)"
fi
echo
echo "Test read script:"
sudo -u "$ACTUAL_USER" "$ACTUAL_HOME/.local/bin/read-update-cache"
echo
echo "=== Next Steps ==="
echo "1. Add this to your fastfetch config (~/.config/fastfetch/config.jsonc):"
echo
echo '   {'
echo '     "type": "command",'
echo '     "key": "Updates",'
echo '     "shell": "$(/home/userName/.local/bin/read-update-cache)"'
echo '   }'
echo
echo "2. Test fastfetch:"
echo "   fastfetch"
echo
echo "=== Useful Commands ==="
echo "Check timer status:    systemctl status update-check-cache.timer"
echo "View service logs:     journalctl -u update-check-cache.service"
echo "Manual update check:   sudo systemctl start update-check-cache.service"
echo "Next scheduled run:    systemctl list-timers update-check-cache.timer"
