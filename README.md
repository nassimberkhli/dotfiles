# dotfiles
My configuration for ArchLinux Hyprland
<img width="1921" height="1080" alt="image" src="https://github.com/user-attachments/assets/4dea7790-e805-4bf7-a4ae-58752c40fe76" />
<img width="1921" height="1080" alt="image" src="https://github.com/user-attachments/assets/9e03bf98-8131-4468-8535-38d1c5c7a32b" />

## 1 - Init archLinux with Hyprland

1 - boot archlinux
2 - get WIFI

```
  iwctl
  station [your_station (ex: wlan0)] connect your_ssid_wifi
```

3 - install archLinux package

```
archinstall
```

4 - Config archLinux

```
  Profile -> minimal
  package -> hyprland, sddm, kitty, fish, git, firefox, neovim, openssh
  install
  reboot
```

## 2 - Init Hyprland

```
sudo systemctl enable sddm.service
sudo systemctl start sddm.service
```

## 3 - Get my repos

1 - open a Terminal

```
Windows (or Command) + q
```

2 - create your ssh key & clone

```
mkdir ~/.ssh
cd ~/.ssh
ssh-keygen -a 100 -t ed25519
ssh -vT git@github.com

git config --global user.email "your_mail"
git config --global user.name "name"
cd
```

3 - copy your ~/.ssh/yourFile.pub in your github account

```
your profile -> ssh key -> add ssh key
```

4 - clone

```
git clone git@github.com:nassimberkhli/dotfiles.git
```

5 - install my hyprland config

```
cd dotfiles
./install.sh
```

## Waybar

Hover over the clock to see the current month. Scroll to browse months.
Moving the pointer away resets the calendar to the current month.

Hover over the server icon to see CPU usage, memory usage and temperature
above the Docker containers and listening ports. Left-click to open the
server menu or right-click to launch `btop`.

Hover over the volume icon to open the mixer. Scroll on the icon to change
the master volume or click it to mute. The panel includes per-stream volumes,
device selection, automatic headset switching and optional pause on unplug.

`./install.sh` and `./update.sh --system` compile both Waybar modules and set
their absolute paths for the current user. After editing the installed C sources,
rebuild and reload Waybar with

```sh
make -C ~/.config/waybar/clock
make -C ~/.config/waybar/mixer
pkill -USR2 -x waybar
```

`./update.sh --repos` saves the sources. The compiled modules and personal
preferences in `~/.local/state/waybar/` stay local.
