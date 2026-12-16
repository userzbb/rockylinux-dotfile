# Rocky Linux Niri / DMS Dotfiles

Personal Rocky Linux 10 / EL10 desktop configuration and one-shot installer for:

- [niri](https://github.com/YaLTeR/niri) scrollable tiling Wayland compositor
- [DMS (Dux Modular Shell)](https://github.com/duxlabs-dev/dux-shell)
- [ghostty](https://ghostty.org/) terminal
- [Fcitx5](https://fcitx-im.org/) Chinese input method (Flatpak)
- [mihomo](https://github.com/MetaCubeX/mihomo) proxy with metacubexd dashboard
- [yazi](https://yazi-rs.github.io/) terminal file manager
- [Oh My Zsh](https://ohmyz.sh/) with plugins
- greetd + dms-greeter graphical login
- AMD GPU firmware setup for EL10

## Repository layout

```text
.dotfile/
├── install-niri.sh                 # Rocky Linux 10 minimal installer
├── .zshrc / .zprofile              # Zsh + Oh My Zsh configuration
├── .config/
│   ├── niri/                       # niri config + DMS-generated includes
│   ├── dms/settings.json           # DMS settings
│   ├── ghostty/                    # Ghostty config + DMS theme
│   ├── mihomo/config.yaml          # Generic mihomo template
│   ├── systemd/user/mihomo.service # mihomo user service
│   ├── environment.d/              # Fcitx5 / IBus environment
│   ├── autostart/                  # Fcitx5 autostart
│   ├── gtk-3.0 / gtk-4.0 / alacritty/  # DMS generated themes
│   └── ...
├── .local/state/dms/session.json   # DMS state used by greeter sync
├── .cache/dms/dms-colors.json      # DMS colors used by greeter sync
└── .var/app/org.fcitx.Fcitx5/      # Fcitx5 Flatpak profile and addon config
```

## Requirements

- Rocky Linux 10 (or compatible EL10) x86_64, minimal install with network access
- Normal user in the `wheel` group with `sudo` access
- AMD GPU is assumed (`amd-gpu-firmware` is installed by the script)
  - Intel GPU: also install `intel-gpu-firmware`
  - NVIDIA: requires RPM Fusion nonfree and NVIDIA driver setup, not covered here
- No display manager is required before running the script; the script installs and configures `greetd + dms-greeter`

## Installation

Copy the whole repository to the target user's home as `~/.dotfile`:

```bash
# on target machine, either:
git clone https://github.com/userzbb/rockylinux-dotfile.git ~/.dotfile

# or from another machine:
rsync -a /path/to/.dotfile/ user@target:~/.dotfile/
```

Then run the installer as the normal user:

```bash
cd ~/.dotfile
chmod +x install-niri.sh
./install-niri.sh
```

During installation the script will ask for:

1. **Mihomo subscription URL** — entered manually, not stored in this repository
2. **Mihomo external-controller secret** — can be left empty to auto-generate

You can also pass them non-interactively:

```bash
MIHOMO_SUBSCRIPTION_URL='https://example.com/sub' \
MIHOMO_SECRET='your-secret' \
./install-niri.sh
```

After installation reboot:

```bash
sudo reboot
```

The system will boot into the greetd + dms-greeter login screen, then log into niri.

## What the installer does

1. Installs base tools (`wget`, `curl`, `git`, `gzip`, `unzip`, `tar`, `ca-certificates`) and enables EPEL, CRB, RPM Fusion Free, and COPR repositories
2. Installs niri, DMS, ghostty, zsh, yazi, ffmpeg, 7zip, clipboard tools, AMD GPU firmware, Flatpak, IBus and related dependencies
3. Downloads zoxide and JetBrainsMono Nerd Font
4. Generates baseline niri/DMS/ghostty configuration
5. Installs Fcitx5 + Chinese Addons via Flatpak and configures IBus bridge, pinyin profile and autostart
6. Installs zsh, Oh My Zsh and plugins (`fzf`, `zsh-autosuggestions`, `zsh-completions`, `zsh-history-substring-search`, `zsh-syntax-highlighting`), enables zoxide and sets zsh as default shell
7. Prompts for mihomo subscription/secret, deploys dotfiles and replaces `__SUBSCRIPTION_URL__` / `__MIHOMO_SECRET__`
8. Downloads mihomo binary, Geo databases and metacubexd UI, enables `mihomo.service`
9. Enables `dms.service` and configures `greetd + dms-greeter`

## Security notes

- This is a public repository. Never commit real subscription URLs, proxy node lists, API secrets, tokens or passwords.
- `mihomo/config.yaml` in this repository contains only the generic provider template:
  - `__SUBSCRIPTION_URL__`
  - `__MIHOMO_SECRET__`
- The installer substitutes these at deployment time.
- The current live `~/.config/mihomo/config.yaml` is not part of this repository.
- Local-only values are kept in ignored files:
  - `.config/mihomo/.env` — `MIHOMO_SUBSCRIPTION_URL` and `MIHOMO_SECRET`
  - `.config/mihomo/proxies.yaml` — cached provider nodes
- `install-niri.sh` automatically loads `.config/mihomo/.env` when present, so local reinstalls do not prompt for the subscription URL or secret.

## Notes

- Configurations in `~/.config` are copied from `~/.dotfile` by the installer; they are not symlinked.
- `dms-greeter sync` requires the user to be in the `greeter` group; log out/in after first setup for group membership to apply.
- If mihomo nodes are updated from the subscription, mihomo refreshes the provider automatically every hour; for a manual update restart `mihomo.service`.
- For a fresh machine whose network cannot reach GitHub directly, prepare a proxy or download mihomo/zoxide/Nerd Font manually before running the script.
