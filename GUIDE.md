# Install and Configure Hyprland with SDDM on Void Linux
**Note on shell prerequisites:** The file-writing commands contained in this guide (based on `tee` and *heredoc* `EOF`) are designed to be compatible with the **Bash** shell. If you are using an alternative shell such as `fish` or `zsh`, start an interactive session first by running:

 ``` bash
 bash
 ```




## 1. Install Base Packages

Synchronize the system repositories, add the Hyprland repository and install all the necessary packages:

```bash
sudo cp /usr/share/xbps.d/00-repository-main.conf /etc/xbps.d/
sudo sed -i "1i repository=https://mirror.black-hole.dev/$(xbps-uhelper arch)" /etc/xbps.d/00-repository-main.conf
sudo xbps-install -Syu
sudo xbps-install -S hyprland hyprland-devel hyprland-guiutils xdg-desktop-portal-hyprland sddm xorg-minimal dbus elogind kitty mesa-dri noto-fonts-ttf noto-fonts-emoji nerd-fonts-symbols-ttf font-awesome6
fc-cache -fv  # to refresh font cache
```

*(Note: Instead of `kitty`, you can install any other terminal such as `alacritty` or `xterm`)*

### Verify
Check that the main packages are installed:

```bash
which <packages_to_check>
```




## 2. Enable System Services (runit)

Void Linux uses **runit** as its init system and does not automatically start daemons after installation. Create the symbolic links to enable `dbus` and `elogind`:

```bash
sudo ln -sv /etc/sv/dbus /var/service/
sudo ln -sv /etc/sv/elogind /var/service/
```

### Verify
Make sure both services are active (the output must start with `run:`):

```bash
sudo sv status dbus elogind
```




## 3. Configure SDDM

`sddm` automatically reads `/usr/share/wayland-sessions/hyprland.desktop`, but it's better to generate the base config to ensure everything works:

```bash
sudo mkdir -p /etc/sddm.conf.d
sudo tee /etc/sddm.conf.d/wayland.conf << 'EOF'
[General]
DisplayServer=x11

[Wayland]
SessionDir=/usr/share/wayland-sessions
EOF
```


### **Optional**: Enable Autologin
If you want to log directly into `hyprland` without entering a password at boot, run this command:
```bash
sudo tee /etc/sddm.conf.d/wayland.conf << 'EOF'
[General]
DisplayServer=x11

[Wayland]
SessionDir=/usr/share/wayland-sessions

[Autologin]
User=<tuo_utente>
Session=hyprland
EOF
```
### Verify
Check the actual contents of the configuration file:

```bash
cat /etc/sddm.conf.d/wayland.conf
```




## 4. Start the `sddm` Service

If you have another display manager active (e.g., `lightdm`, `emptty`, `gdm`), remove its symbolic link from `/var/service/` first, then enable `sddm`:

```bash
sudo ln -sv /etc/sv/sddm /var/service/
```

The service will start immediately and switch you to `tty7`, but it's better to reboot the system via ssh or another tty.

### Verify
If you run the check from another TTY, verify that the daemon is running:

```bash
sudo sv status sddm
```




## 5. First Login to Hyprland
On the `sddm` login screen, enter your **username** and **password** and `hyprland` will start.

* Press `$mod+q` to open the terminal emulator.
* Press `$mod+m` to exit `hyprland`.
