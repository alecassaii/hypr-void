# Hyprland + SDDM

This repo contains a guide to install `hyprland` with `sddm` (display manager) with a port of [simple hyprland shell](https://github.com/gaurav23b/simple-hyprland) as the desktop.
**The shell will NOT be installed automatically!**

![Preview](setup.png)

Requirements: Void Linux with runit, a normal user with `sudo` access, and Bash.


# Install

To install the window manager you can follow the [guide](GUIDE.md) or use the install script by cloning the repo:

```bash
git clone https://github.com/alecassaii/hypr-void.git
cd hypr-void
chmod +x install.sh
./install.sh
```

Run it as your normal user, not as root. It asks for your sudo password when needed.

It's a good idea to preview the changes first:

```bash
./install.sh --dry-run
```

or use this one-line command to install right away:

```bash
curl -fsSL https://raw.githubusercontent.com/alecassaii/hypr-void/refs/heads/main/install.sh | bash
```


## Options

| Flag | Long form | Description |
|------|-----------|-------------|
| `-a` | `--autologin` | Log straight into Hyprland at boot, without a password prompt |
| `-u NAME` | `--user NAME` | User for autologin (default: the current user) |
| `-T PKG` | `--terminal PKG` | Terminal emulator package to install (default: `kitty`) |
| `-R` | `--no-repo` | Don't add the Hyprland repository (`mirror.black-hole.dev`) |
| `-D` | `--no-devel` | Don't install `hyprland-devel` (needed only for building plugins) |
| `-n` | `--no-start` | Enable `sddm` but don't start it now; it will run at the next boot |
| `-y` | `--yes` | Don't ask for confirmation |
| `-d` | `--dry-run` | Show what would be done without changing anything |
| `-h` | `--help` | Show the help message |

Examples:

```bash
./install.sh --autologin
./install.sh --terminal alacritty --no-devel
./install.sh -a -u myuser -y
```


## What the script does

1. **Pre-flight checks:** verifies Bash, that you're not root, that the system is Void Linux, the required tools, sudo access, runit, free disk space and network reachability.
2. **Hyprland repository:** adds the Hyprland repository to `/etc/xbps.d/00-repository-main.conf` (skipped with `--no-repo`, and skipped if already present).
3. **Packages:** runs a full system update, installs only the missing packages, and refreshes the font cache.
4. **Core services:** enables `dbus` and `elogind` and checks that they're running.
5. **SDDM configuration:** writes `/etc/sddm.conf.d/wayland.conf`, backing up any existing file first. With `--autologin` it also adds the autologin block.
6. **Other display managers:** detects `lightdm`, `emptty`, `gdm`, `lxdm`, `slim` and `greetd`, and asks before disabling any of them.
7. **SDDM service:** enables `sddm` and checks that it's running.
8. **Summary:** prints the results and next steps.

The script shows a summary at the end with the number of OK results, warnings and errors. It exits with an error code if anything failed.


## Differences from the guide

- The repository, `hyprland-devel` and the autologin setup are optional flags instead of manual steps.
- The script backs up an existing SDDM configuration before overwriting it.
- Other display managers are detected and can be disabled automatically.
- Each step is checked, and the script stops if a required service doesn't start.


# Post-installation

After the installation you can log in on the `sddm` screen with your user and password and enjoy your barebone `hyprland`.

- `$mod+q` opens the terminal emulator.
- `$mod+m` exits Hyprland.

If you enabled autologin, you'll go straight into Hyprland at the next boot; and if the script switched you away from a running graphical session, reboot or login over ssh or another tty to make sure everything is applied.

## Shell
You can install a beautiful shell via an install script. Just go inside the `shell/` directory and run these commands:
```bash
chmod +x install.sh
./install.sh
```
You can see some install options by typing:
```bash
./install.sh -h    # or --help
```

## SDDM theme
I suggest using [purple_leaves.conf](https://github.com/Keyitdev/sddm-astronaut-theme/blob/master/Themes/purple_leaves.conf) from the themes in [this repository](https://github.com/Keyitdev/sddm-astronaut-theme). The steps on how to apply the theme is in the repo README.
