#!/usr/bin/env bash
# =============================================================================
#  hypr-void-install.sh
#  Installs and configures Hyprland + SDDM on Void Linux.
#  This script simply automates the steps in GUIDE.md.
# =============================================================================

set -Eeuo pipefail

# ----------------------------- Defaults --------------------------------------
TERMINAL_PKG="kitty"
USE_REPO=true
WITH_DEVEL=true
AUTOLOGIN=false
TARGET_USER="$(id -un)"
ASSUME_YES=false
DRY_RUN=false
START_SERVICE=true

MIRROR_URL="https://mirror.black-hole.dev"
REPO_CONF_SRC=/usr/share/xbps.d/00-repository-main.conf
REPO_CONF_DST=/etc/xbps.d/00-repository-main.conf
SDDM_CONF_DIR=/etc/sddm.conf.d
SDDM_CONF="$SDDM_CONF_DIR/wayland.conf"
WAYLAND_SESSION=/usr/share/wayland-sessions/hyprland.desktop

BASE_PKGS=(hyprland hyprland-guiutils xdg-desktop-portal-hyprland sddm xorg-minimal
           dbus elogind mesa-dri noto-fonts-ttf noto-fonts-emoji
           nerd-fonts-symbols-ttf font-awesome6)
OTHER_DMS=(lightdm emptty gdm lxdm slim greetd)
MIN_FREE_MB=500

# ----------------------------- Look & feel -----------------------------------
if [[ -t 1 ]] && command -v tput >/dev/null 2>&1 && [[ $(tput colors 2>/dev/null || echo 0) -ge 8 ]]; then
    C_RESET=$'\e[0m'; C_BOLD=$'\e[1m'; C_DIM=$'\e[2m'
    C_RED=$'\e[31m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'
    C_BLUE=$'\e[34m'; C_CYAN=$'\e[36m'
else
    C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""
fi

WIDTH=64
SUMMARY=()      # "STATUS|description"
STEP_NO=0
TOTAL_STEPS=8

line() { printf '%s%*s%s\n' "$C_DIM" "$WIDTH" '' "$C_RESET" | tr ' ' '─'; }

banner() {
    echo
    printf '%s╔' "$C_CYAN"; printf '═%.0s' $(seq 1 $((WIDTH-2))); printf '╗%s\n' "$C_RESET"
    printf '%s║%s%s%-*s%s%s║%s\n' "$C_CYAN" "$C_RESET" "$C_BOLD" $((WIDTH-2)) \
        "  Hyprland + SDDM installer for Void Linux" "$C_RESET" "$C_CYAN" "$C_RESET"
    printf '%s╚' "$C_CYAN"; printf '═%.0s' $(seq 1 $((WIDTH-2))); printf '╝%s\n' "$C_RESET"
}

step()  { STEP_NO=$((STEP_NO+1)); echo; line; printf '%s%s[%d/%d]%s %s%s%s\n' "$C_BOLD" "$C_BLUE" "$STEP_NO" "$TOTAL_STEPS" "$C_RESET" "$C_BOLD" "$1" "$C_RESET"; line; }
info()  { printf '  %s•%s %s\n' "$C_CYAN" "$C_RESET" "$1"; }
ok()    { printf '  %s✔%s %s\n' "$C_GREEN" "$C_RESET" "$1"; SUMMARY+=("OK|$1"); }
warn()  { printf '  %s⚠%s %s\n' "$C_YELLOW" "$C_RESET" "$1"; SUMMARY+=("WARN|$1"); }
fail()  { printf '  %s✘%s %s\n' "$C_RED" "$C_RESET" "$1" >&2; SUMMARY+=("FAIL|$1"); }
die()   { fail "$1"; echo; printf '%sAborted.%s\n' "$C_RED" "$C_RESET" >&2; exit 1; }

confirm() {
    $ASSUME_YES && return 0
    local reply
    read -r -p "  ${C_YELLOW}?${C_RESET} $1 [y/N] " reply
    [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]
}

# Run a command (or just print it in dry-run mode)
run() {
    if $DRY_RUN; then
        printf '  %s[dry-run]%s %s\n' "$C_DIM" "$C_RESET" "$*"
    else
        "$@"
    fi
}

on_error() {
    local code=$? line_no=$1
    echo >&2
    printf '%s✘ Unexpected error at line %s (exit code %s).%s\n' "$C_RED" "$line_no" "$code" "$C_RESET" >&2
    exit "$code"
}
trap 'on_error $LINENO' ERR

# ----------------------------- Usage -----------------------------------------
usage() {
    cat <<EOF
Usage: ${0##*/} [options]

Options:
  -a, --autologin        Enable SDDM autologin straight into Hyprland
  -u, --user NAME        User for autologin (default: current user: $TARGET_USER)
  -T, --terminal PKG     Terminal emulator package (default: $TERMINAL_PKG)
  -R, --no-repo          Do not add the Hyprland repository ($MIRROR_URL)
  -D, --no-devel         Do not install hyprland-devel (needed for plugins)
  -n, --no-start         Enable SDDM but do not start it right now
  -y, --yes              Do not ask for confirmation
  -d, --dry-run          Show what would be done without changing anything
  -h, --help             Show this help

Example:
  ./${0##*/} --autologin --terminal alacritty
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -a|--autologin) AUTOLOGIN=true ;;
        -u|--user)      TARGET_USER="${2:?missing value for $1}"; shift ;;
        -T|--terminal)  TERMINAL_PKG="${2:?missing value for $1}"; shift ;;
        -R|--no-repo)   USE_REPO=false ;;
        -D|--no-devel)  WITH_DEVEL=false ;;
        -n|--no-start)  START_SERVICE=false ;;
        -y|--yes)       ASSUME_YES=true ;;
        -d|--dry-run)   DRY_RUN=true ;;
        -h|--help)      usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage; exit 2 ;;
    esac
    shift
done

PKGS=("${BASE_PKGS[@]}" "$TERMINAL_PKG")
$WITH_DEVEL && PKGS+=(hyprland-devel)

# ----------------------------- Helpers ---------------------------------------
pkg_installed() { xbps-query "$1" >/dev/null 2>&1; }

wait_for_service() {   # wait_for_service <name> [timeout_s]
    local svc="$1" timeout="${2:-15}" i out
    for ((i=0; i<timeout; i++)); do
        out="$(sudo sv status "$svc" 2>&1 || true)"
        [[ "$out" == run:* ]] && return 0
        sleep 1
    done
    return 1
}

enable_service() {     # enable_service <name>
    local svc="$1"
    if [[ -e "/var/service/$svc" ]]; then
        info "Service '$svc' is already enabled."
    else
        [[ -d "/etc/sv/$svc" ]] || die "Service definition /etc/sv/$svc not found (is the package installed?)."
        run sudo ln -sv "/etc/sv/$svc" /var/service/
    fi
}

# ============================================================================
banner
$DRY_RUN && printf '\n  %s*** DRY-RUN MODE: no changes will be made ***%s\n' "$C_YELLOW" "$C_RESET"

# ----------------------------- 1. Pre-flight checks --------------------------
step "Pre-flight checks"

[[ -n "${BASH_VERSION:-}" ]] && ok "Running under Bash ${BASH_VERSION%%(*}" || die "This script requires Bash."

if [[ $EUID -eq 0 ]]; then
    die "Do not run as root. Run as your normal user: the script uses sudo when needed."
fi
ok "Running as regular user: $(id -un)"

# Void Linux?
if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" == "void" ]]; then
        ok "Distribution: Void Linux"
    else
        die "This script is for Void Linux (detected: ${PRETTY_NAME:-unknown})."
    fi
else
    die "Cannot read /etc/os-release: unable to detect the distribution."
fi

# Required tools
for tool in xbps-install xbps-query xbps-uhelper sudo ln tee sv grep sed cp; do
    if command -v "$tool" >/dev/null 2>&1; then
        :
    else
        die "Required command not found: $tool"
    fi
done
ok "Required tools present (xbps, sudo, sv, tee, ...)"

# sudo access
if $DRY_RUN; then
    info "Skipping sudo authentication (dry-run)."
else
    info "Requesting sudo privileges..."
    sudo -v || die "Unable to obtain sudo privileges (is $(id -un) in /etc/sudoers?)."
    # keep sudo alive for the duration of the script
    ( while true; do sudo -n true 2>/dev/null; sleep 50; kill -0 "$$" 2>/dev/null || exit; done ) &
    SUDO_KEEPALIVE_PID=$!
    trap 'kill "${SUDO_KEEPALIVE_PID:-0}" 2>/dev/null || true' EXIT
    ok "sudo privileges obtained"
fi

# runit
if [[ -d /var/service ]]; then
    ok "runit service directory found (/var/service)"
else
    die "/var/service not found: is runit your init system?"
fi

# Disk space
free_mb=$(df -Pm / | awk 'NR==2 {print $4}')
if (( free_mb >= MIN_FREE_MB )); then
    ok "Free disk space: ${free_mb} MB"
else
    warn "Low disk space on / (${free_mb} MB, ${MIN_FREE_MB} MB recommended)"
fi

# Network
if command -v curl >/dev/null 2>&1; then
    net_cmd=(curl -fsI --max-time 8 https://repo-default.voidlinux.org)
    mirror_cmd=(curl -fsI --max-time 8 "$MIRROR_URL")
else
    net_cmd=(ping -c1 -W3 repo-default.voidlinux.org)
    mirror_cmd=(ping -c1 -W3 mirror.black-hole.dev)
fi
if "${net_cmd[@]}" >/dev/null 2>&1; then
    ok "Void repository reachable"
else
    warn "Cannot reach repo-default.voidlinux.org (package installation may fail)"
fi
if $USE_REPO; then
    if "${mirror_cmd[@]}" >/dev/null 2>&1; then
        ok "Hyprland repository mirror reachable"
    else
        warn "Cannot reach $MIRROR_URL (Hyprland packages may fail to install)"
    fi
fi

# Autologin user
if $AUTOLOGIN; then
    if id "$TARGET_USER" >/dev/null 2>&1; then
        ok "Autologin user exists: $TARGET_USER"
    else
        die "Autologin user '$TARGET_USER' does not exist."
    fi
fi

# Planned configuration
echo
info "Planned configuration:"
printf '      %-16s %s\n' "Hyprland repo:" "$($USE_REPO && echo "yes ($MIRROR_URL)" || echo no)"
printf '      %-16s %s\n' "Terminal:"      "$TERMINAL_PKG"
printf '      %-16s %s\n' "hyprland-devel:" "$($WITH_DEVEL && echo yes || echo no)"
printf '      %-16s %s\n' "Autologin:"     "$($AUTOLOGIN && echo "yes ($TARGET_USER)" || echo no)"
echo
confirm "Proceed with installation?" || die "Cancelled by user."

# ----------------------------- 2. Hyprland repository ------------------------
step "Adding the Hyprland repository"

if $USE_REPO; then
    repo_line="repository=${MIRROR_URL}/$(xbps-uhelper arch)"
    if [[ -f "$REPO_CONF_DST" ]] && grep -qxF "$repo_line" "$REPO_CONF_DST"; then
        ok "Repository already configured in $REPO_CONF_DST"
    else
        [[ -f "$REPO_CONF_DST" ]] || run sudo cp "$REPO_CONF_SRC" "$REPO_CONF_DST"
        run sudo sed -i "1i ${repo_line}" "$REPO_CONF_DST"
        $DRY_RUN || ok "Repository added: ${repo_line#repository=}"
    fi
else
    info "Skipping repository setup (--no-repo)."
fi

# ----------------------------- 3. Packages -----------------------------------
step "Installing packages"

info "Synchronizing repositories and updating the system..."
run sudo xbps-install -Sy xbps
run sudo xbps-install -Syu

missing=()
for p in "${PKGS[@]}"; do
    pkg_installed "$p" || missing+=("$p")
done

if ((${#missing[@]})); then
    info "Installing: ${missing[*]}"
    run sudo xbps-install -Sy "${missing[@]}"
else
    info "All packages are already installed."
fi

info "Refreshing font cache..."
run fc-cache -f

if ! $DRY_RUN; then
    for p in "${PKGS[@]}"; do
        if pkg_installed "$p"; then
            printf '      %s✔%s %s\n' "$C_GREEN" "$C_RESET" "$p"
        else
            fail "Package not installed: $p"
            die "Package installation failed."
        fi
    done
    ok "All packages installed (${#PKGS[@]})"
    if [[ -f "$WAYLAND_SESSION" ]]; then
        ok "Session file found: $WAYLAND_SESSION"
    else
        warn "$WAYLAND_SESSION not found: Hyprland may not appear in the session list"
    fi
fi

# ----------------------------- 4. Core services ------------------------------
step "Enabling system services (runit)"

enable_service dbus
enable_service elogind

if ! $DRY_RUN; then
    for svc in dbus elogind; do
        if wait_for_service "$svc" 15; then
            ok "Service running: $svc"
        else
            fail "Service not running: $svc ($(sudo sv status "$svc" 2>&1 || true))"
            die "Cannot continue without $svc."
        fi
    done
fi

# ----------------------------- 5. SDDM config --------------------------------
step "Configuring SDDM"

build_conf() {
    cat <<EOF
[General]
DisplayServer=x11

[Wayland]
SessionDir=/usr/share/wayland-sessions
EOF
    if $AUTOLOGIN; then
        cat <<EOF

[Autologin]
User=${TARGET_USER}
Session=hyprland
EOF
    fi
}

if $DRY_RUN; then
    info "Would write ${SDDM_CONF} with:"
    build_conf | sed 's/^/      /'
else
    sudo mkdir -p "$SDDM_CONF_DIR"
    if [[ -f "$SDDM_CONF" ]]; then
        backup="${SDDM_CONF}.bak.$(date +%Y%m%d-%H%M%S)"
        sudo cp -a "$SDDM_CONF" "$backup"
        ok "Existing configuration backed up to $backup"
    fi
    build_conf | sudo tee "$SDDM_CONF" >/dev/null
    ok "Configuration written to $SDDM_CONF"

    info "Current contents of $SDDM_CONF:"
    sed 's/^/      /' "$SDDM_CONF"
    checks=("DisplayServer=x11" "SessionDir=/usr/share/wayland-sessions")
    if $AUTOLOGIN; then
        checks+=("User=${TARGET_USER}" "Session=hyprland")
    fi
    for key in "${checks[@]}"; do
        grep -qx "$key" "$SDDM_CONF" || die "Configuration check failed: missing '$key'"
    done
    ok "Configuration verified"
    if $AUTOLOGIN; then
        ok "Autologin enabled for '$TARGET_USER' (session: hyprland)"
    fi
fi

# ----------------------------- 6. Other display managers ---------------------
step "Checking for other display managers"

found_dm=()
for dm in "${OTHER_DMS[@]}"; do
    [[ -e "/var/service/$dm" ]] && found_dm+=("$dm")
done

if ((${#found_dm[@]})); then
    warn "Active display manager(s) detected: ${found_dm[*]}"
    for dm in "${found_dm[@]}"; do
        if confirm "Disable '$dm' (remove /var/service/$dm)?"; then
            run sudo rm -v "/var/service/$dm"
            $DRY_RUN || ok "Disabled display manager: $dm"
        else
            warn "'$dm' left enabled: it may conflict with sddm"
        fi
    done
else
    ok "No conflicting display managers found"
fi

# ----------------------------- 7. Start SDDM ---------------------------------
step "Enabling the sddm service"

if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    warn "You seem to be inside a graphical session: starting sddm will switch you to tty7."
fi

if $START_SERVICE; then
    if [[ -e /var/service/sddm ]]; then
        info "Service 'sddm' is already enabled."
    else
        if confirm "Enable sddm now? It starts immediately and switches to tty7."; then
            enable_service sddm
        else
            warn "sddm not enabled. Enable later with: sudo ln -sv /etc/sv/sddm /var/service/"
        fi
    fi
else
    info "Skipping start (--no-start). Enable later with: sudo ln -sv /etc/sv/sddm /var/service/"
fi

if ! $DRY_RUN && [[ -e /var/service/sddm ]]; then
    if wait_for_service sddm 15; then
        ok "Service running: sddm"
    else
        fail "sddm is not running ($(sudo sv status sddm 2>&1 || true))"
    fi
fi

# ----------------------------- 8. Summary ------------------------------------
step "Summary"

n_ok=0; n_warn=0; n_fail=0
for entry in "${SUMMARY[@]}"; do
    status="${entry%%|*}"; msg="${entry#*|}"
    case "$status" in
        OK)   n_ok=$((n_ok+1));     printf '  %s✔%s %s\n' "$C_GREEN"  "$C_RESET" "$msg" ;;
        WARN) n_warn=$((n_warn+1)); printf '  %s⚠%s %s\n' "$C_YELLOW" "$C_RESET" "$msg" ;;
        FAIL) n_fail=$((n_fail+1)); printf '  %s✘%s %s\n' "$C_RED"    "$C_RESET" "$msg" ;;
    esac
done

echo
line
printf '  %s%d OK%s   %s%d warnings%s   %s%d errors%s\n' \
    "$C_GREEN" "$n_ok" "$C_RESET" "$C_YELLOW" "$n_warn" "$C_RESET" "$C_RED" "$n_fail" "$C_RESET"
line

if $DRY_RUN; then
    echo; info "Dry-run finished: nothing was changed."
    exit 0
fi

echo
printf '%sNext steps%s\n' "$C_BOLD" "$C_RESET"
info "Log in on tty7 (Ctrl+Alt+F7) with your username and password: Hyprland starts automatically."
info "Press \$mod+q to open the terminal ($TERMINAL_PKG) and \$mod+m to exit Hyprland."
if $AUTOLOGIN; then
    info "Autologin is enabled: you will go straight into Hyprland at the next boot."
fi
info "If sddm switched you away from a running session, rebooting (or logging in via ssh) is the safest way to apply everything."
echo

(( n_fail == 0 )) || exit 1
