#!/bin/bash
# install-update-system.sh
# One-command installer for the update-system script

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_header() {
    echo -e "\n${BLUE}===${NC} $1 ${BLUE}===${NC}"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

# Check if running as root
if [ "$EUID" -eq 0 ]; then
    print_error "Don't run this installer as root. It will ask for sudo when needed."
    exit 1
fi

print_header "Installing update-system script"

# 1. Create directories
print_header "Creating directories"
mkdir -p ~/.local/bin
mkdir -p ~/.local/share
print_success "Directories created"

# 2. Install dnf-utils
print_header "Installing dnf-utils"
if rpm -q dnf-utils &>/dev/null; then
    print_warning "dnf-utils already installed"
else
    sudo dnf install -y dnf-utils
    print_success "dnf-utils installed"
fi

# 3. Create the update-system script
print_header "Creating update-system script"

cat > ~/.local/bin/update-system << 'EOF'
#!/bin/bash
# ~/.local/bin/update-system
# Unified system update script for Fedora with logging, dry-run, and reboot checks

set -e  # Exit on error

# Configuration
LOG_FILE="$HOME/.local/share/update-system.log"
LOCK_FILE="/tmp/update-system.lock"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored headers
print_header() {
    echo -e "\n${BLUE}===${NC} $1 ${BLUE}===${NC}"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

# Cleanup function
cleanup() {
    rm -f "$LOCK_FILE"
}

trap cleanup EXIT

# Check if already running
if [ -f "$LOCK_FILE" ]; then
    print_error "Update script is already running (lock file exists: $LOCK_FILE)"
    exit 1
fi

# Create lock file
touch "$LOCK_FILE"

# Check if running as root (we shouldn't be)
if [ "$EUID" -eq 0 ]; then
    print_error "Don't run this script as root. It will ask for sudo when needed."
    exit 1
fi

# Create log directory if it doesn't exist
mkdir -p "$(dirname "$LOG_FILE")"

# Dry-run mode: show what will be updated
if [[ "$1" == "-n" ]] || [[ "$1" == "--dry-run" ]]; then
    print_header "DNF updates available"
    if sudo dnf check-update --refresh; then
        print_warning "No DNF updates available"
    else
        if [ $? -eq 100 ]; then
            # Updates available, already displayed by check-update
            echo ""
        fi
    fi
    
    print_header "Flatpak updates available"
    FLATPAK_UPDATES=$(flatpak remote-ls --updates 2>/dev/null)
    if [ -z "$FLATPAK_UPDATES" ]; then
        print_warning "No Flatpak updates available"
    else
        echo "$FLATPAK_UPDATES"
    fi
    
    exit 0
fi

# Log everything to file (append mode with timestamps)
exec > >(tee -a "$LOG_FILE") 2>&1
echo ""
echo "=========================================="
echo "Update started at $(date)"
echo "=========================================="

# Start updates
print_header "Checking for DNF updates"

# Refresh metadata first
if sudo dnf check-update --refresh; then
    print_warning "No DNF updates available"
    DNF_UPDATED=false
else
    # check-update returns 100 if updates exist, 0 if none
    if [ $? -eq 100 ]; then
        print_header "Updating DNF packages"
        sudo dnf upgrade -y
        print_success "DNF packages updated"
        DNF_UPDATED=true
    else
        print_error "DNF check failed"
        exit 1
    fi
fi

print_header "Checking for Flatpak updates"

# Check if flatpak has updates
FLATPAK_UPDATES=$(flatpak remote-ls --updates 2>/dev/null | wc -l)

if [ "$FLATPAK_UPDATES" -gt 0 ]; then
    print_header "Updating Flatpak packages ($FLATPAK_UPDATES available)"
    flatpak update -y
    print_success "Flatpak packages updated"
    FLATPAK_UPDATED=true
else
    print_warning "No Flatpak updates available"
    FLATPAK_UPDATED=false
fi

print_header "Cleaning up"

# Remove unused DNF packages
AUTOREMOVE_OUTPUT=$(sudo dnf autoremove -y 2>&1)
if echo "$AUTOREMOVE_OUTPUT" | grep -q "Nothing to do"; then
    print_warning "No DNF packages to autoremove"
else
    print_success "Removed unused DNF packages"
fi

# Remove unused Flatpak packages
FLATPAK_UNUSED=$(flatpak uninstall --unused -y 2>&1)
if echo "$FLATPAK_UNUSED" | grep -q "Nothing unused to uninstall"; then
    print_warning "No unused Flatpak packages"
else
    print_success "Removed unused Flatpak packages"
fi

# Clean DNF cache (saves disk space)
print_header "Cleaning package cache"
sudo dnf clean all
print_success "DNF cache cleaned"

# Check if reboot is needed (requires dnf-utils)
print_header "Checking system status"

if command -v needs-restarting &> /dev/null; then
    if sudo needs-restarting -r &> /dev/null; then
        print_success "No reboot required"
        REBOOT_NEEDED=false
    else
        print_warning "Reboot recommended (kernel, systemd, or glibc may have been updated)"
        REBOOT_NEEDED=true
    fi
    
    # Check for services that need restarting
    SERVICES_TO_RESTART=$(sudo needs-restarting -s 2>/dev/null | grep -v "^$" || true)
    if [ -n "$SERVICES_TO_RESTART" ]; then
        print_warning "Services that may need restarting:"
        echo "$SERVICES_TO_RESTART" | sed 's/^/  /'
    fi
else
    print_warning "Install 'dnf-utils' for reboot detection: sudo dnf install dnf-utils"
    REBOOT_NEEDED=unknown
fi

# Final summary
print_header "Update Summary"
echo -e "${GREEN}✓ System update complete${NC}"
echo ""
echo "Summary:"
[ "$DNF_UPDATED" = true ] && echo "  • DNF packages: Updated" || echo "  • DNF packages: Already up to date"
[ "$FLATPAK_UPDATED" = true ] && echo "  • Flatpak packages: Updated" || echo "  • Flatpak packages: Already up to date"
[ "$REBOOT_NEEDED" = true ] && echo -e "  • Reboot: ${YELLOW}Recommended${NC}" || echo "  • Reboot: Not required"
echo ""
echo "Log file: $LOG_FILE"
echo "Completed at $(date)"

# Send desktop notification if in graphical session
if [ -n "$DISPLAY" ] && command -v notify-send &> /dev/null; then
    if [ "$REBOOT_NEEDED" = true ]; then
        notify-send -u normal "System Update Complete" "Reboot recommended\n\nDNF: $([ "$DNF_UPDATED" = true ] && echo "Updated" || echo "No updates")\nFlatpak: $([ "$FLATPAK_UPDATED" = true ] && echo "Updated" || echo "No updates")"
    else
        notify-send -u low "System Update Complete" "DNF: $([ "$DNF_UPDATED" = true ] && echo "Updated" || echo "No updates")\nFlatpak: $([ "$FLATPAK_UPDATED" = true ] && echo "Updated" || echo "No updates")"
    fi
fi
EOF

chmod +x ~/.local/bin/update-system
print_success "update-system script created and made executable"

# 4. Add to PATH if needed
print_header "Configuring PATH"

if echo "$PATH" | grep -q "$HOME/.local/bin"; then
    print_warning "~/.local/bin already in PATH"
else
    # Check which shell config file to use
    if [ -f ~/.bashrc ]; then
        SHELL_RC=~/.bashrc
    elif [ -f ~/.zshrc ]; then
        SHELL_RC=~/.zshrc
    else
        SHELL_RC=~/.bashrc
    fi
    
    # Add PATH export
    if ! grep -q 'export PATH="$HOME/.local/bin:$PATH"' "$SHELL_RC" 2>/dev/null; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$SHELL_RC"
        print_success "Added ~/.local/bin to PATH in $SHELL_RC"
    else
        print_warning "PATH already configured in $SHELL_RC"
    fi
fi

# 5. Add alias
print_header "Creating alias"

# Detect shell config file
if [ -f ~/.bashrc ]; then
    SHELL_RC=~/.bashrc
elif [ -f ~/.zshrc ]; then
    SHELL_RC=~/.zshrc
else
    SHELL_RC=~/.bashrc
fi

if ! grep -q "alias update='update-system'" "$SHELL_RC" 2>/dev/null; then
    echo "alias update='update-system'" >> "$SHELL_RC"
    print_success "Added 'update' alias to $SHELL_RC"
else
    print_warning "Alias already exists in $SHELL_RC"
fi

# 6. Final summary
print_header "Installation Complete!"

echo ""
echo -e "${GREEN}✓ update-system is ready to use!${NC}"
echo ""
echo "Usage:"
echo "  ${BLUE}update${NC}                 - Run system updates"
echo "  ${BLUE}update --dry-run${NC}       - Check available updates (no changes)"
echo "  ${BLUE}update-system -n${NC}       - Same as --dry-run"
echo ""
echo "Log file: ~/.local/share/update-system.log"
echo ""
echo -e "${YELLOW}Note:${NC} You need to restart your terminal or run:"
echo "  ${BLUE}source $SHELL_RC${NC}"
echo ""
echo "Then test with:"
echo "  ${BLUE}update --dry-run${NC}"

print_header "Testing installation"

# Test if script is executable
if [ -x ~/.local/bin/update-system ]; then
    print_success "Script is executable"
else
    print_error "Script is not executable"
fi

# Test if dnf-utils is installed
if command -v needs-restarting &> /dev/null; then
    print_success "dnf-utils is installed"
else
    print_warning "dnf-utils not found in PATH (may need to restart terminal)"
fi

echo ""
echo -e "${GREEN}Installation successful!${NC} Run ${BLUE}update --dry-run${NC} to test."
