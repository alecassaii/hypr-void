#!/usr/bin/env bash
# Installs all apps from apps.md (xbps + flatpak + spotifast bundle) on Void Linux.
# Run as your normal user (NOT with sudo): sudo is called where needed.

set -u

if [[ $EUID -eq 0 ]]; then
    echo "Run this as your normal user, not root (spotifast is a --user install)." >&2
    exit 1
fi

FAILED=()

# ---------- xbps packages (names are case-sensitive, as in the repos) ----------
XBPS_PKGS=(
    fastfetch
    fish-shell
    ncdu
    grep
    findutils
    steam
    PrismLauncher
    obs
    okular
    kdenlive
    kitty
    btop
    firefox
    ark
    micro
    mpv
    imv
    Solaar
)

# ---------- flatpak apps (flathub) ----------
FLATPAK_APPS=(
    app.zen_browser.zen
    md.obsidian.Obsidian
    com.vscodium.codium
    com.heroicgameslauncher.hgl
    org.virt_manager.virt-manager
    org.localsend.localsend_app
    com.rtosta.zapzap
)

echo "==> Installing xbps packages"
for pkg in "${XBPS_PKGS[@]}"; do
    echo "--> xbps-install -S $pkg"
    sudo xbps-install -Sy "$pkg" || FAILED+=("xbps: $pkg")
done

# ---------- flatpak itself ----------
if ! command -v flatpak >/dev/null 2>&1; then
    echo "==> flatpak not found, installing it"
    sudo xbps-install -Sy flatpak || { echo "Could not install flatpak, aborting flatpak part." >&2; FAILED+=("xbps: flatpak"); }
fi

if command -v flatpak >/dev/null 2>&1; then
    echo "==> Adding flathub remote (system + user)"
    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    echo "==> Installing flatpak apps"
    for app in "${FLATPAK_APPS[@]}"; do
        echo "--> flatpak install flathub $app"
        sudo flatpak install -y flathub "$app" || FAILED+=("flatpak: $app")
    done

    # ---------- spotifast (local bundle, installed but NOT launched) ----------
    echo "==> Installing spotifast from local bundle"
    shopt -s nullglob
    bundles=(/home/cassa/Downloads/spotifast*.flatpak)
    shopt -u nullglob

    if [[ ${#bundles[@]} -eq 0 ]]; then
        echo "No spotifast*.flatpak found in /home/cassa/Downloads" >&2
        FAILED+=("spotifast: bundle not found")
    else
        # if several match, pick the newest by version sort
        bundle=$(printf '%s\n' "${bundles[@]}" | sort -V | tail -n1)
        echo "--> flatpak install --user $bundle"
        flatpak install --user -y "$bundle" || FAILED+=("spotifast")
        echo "    Installed. Launch later with: flatpak run rocks.spotifast.Spotifast"
    fi
fi

# ---------- summary ----------
echo
if [[ ${#FAILED[@]} -eq 0 ]]; then
    echo "All done, everything installed."
else
    echo "Finished with failures:"
    printf '  - %s\n' "${FAILED[@]}"
fi
echo "Note: log out and back in so flatpak apps show up in your launcher."
