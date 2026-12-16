#!/usr/bin/env bash
# install-niri.sh — Rocky Linux 10 minimal 安装 niri + DMS + ghostty + Fcitx5 + mihomo
# 用法：以普通用户运行（脚本内部调用 sudo）
#   chmod +x ~/.dotfile/install-niri.sh
#   ~/.dotfile/install-niri.sh
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.35}"

usage() {
    cat <<'EOF'
用法: ./install-niri.sh

要求:
  - Rocky Linux 10 / EL10 x86_64，已完成最小系统安装并联网
  - 使用普通用户运行，脚本会在需要时调用 sudo（需要该用户在 wheel 组）
  - 安装完成后需要重启，再从 tty 运行 niri-session 或通过显示管理器登录 Niri
  - 运行时会要求手动输入 Mihomo 订阅地址（也可通过环境变量
    MIHOMO_SUBSCRIPTION_URL 提供）

脚本做的事情:
  1. 先安装 wget、curl、git、gzip、unzip、tar、ca-certificates 等基础工具，
     再启用 EPEL、CRB、RPM Fusion Free、niri / danklinux / dms / ghostty / yazi COPR 仓库
  2. 安装 niri、DMS、ghostty、yazi 及官方推荐的 ffmpeg / 7zip / jq / fzf / zoxide /
     Maple Mono 与 JetBrainsMono Nerd Font 等依赖，以及 AMD GPU 固件、Mesa、PipeWire、XWayland 支持等
  3. 把当前用户加入 video、render 组
  4. 运行 dms setup 生成 niri + DMS + ghostty 基础配置
  5. 安装 Flatpak、IBus 桥接模块，并通过 Flatpak 安装 Fcitx5 + 中文输入法插件和 Google Chrome
  6. 安装 zsh、Oh My Zsh 及其插件，并设置默认 shell 为 zsh
  7. 提示输入 Mihomo 订阅地址与控制面板 secret，部署 .dotfile 配置（含 .zshrc/.zprofile）并替换占位符
  8. 下载安装 mihomo 二进制、Geo 数据库、metacubexd 面板并启用 mihomo.service
  9. 启用 dms.service，并配置 greetd + dms-greeter 图形登录界面
 10. 检查安装结果与 niri 配置
EOF
}

case "${1:-}" in
    -h|--help)
        usage
        exit 0
        ;;
    "")
        ;;
    *)
        echo "未知参数: $1" >&2
        usage >&2
        exit 2
        ;;
esac

if [[ ${EUID} -eq 0 ]]; then
    echo "请不要直接用 root 运行本脚本；请用普通用户运行：" >&2
    echo "  ./install-niri.sh" >&2
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "缺少 sudo，请先以 root 执行: dnf install -y sudo" >&2
    exit 1
fi

if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "==> 系统: ${PRETTY_NAME:-unknown}"
fi

if [[ "$(uname -m)" != "x86_64" ]]; then
    echo "警告: 当前架构为 $(uname -m)，脚本中的 COPR 仓库和 mihomo 二进制默认只支持 x86_64。" >&2
fi

TARGET_USER="${USER}"
if ! id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx wheel; then
    echo "警告: 用户 $TARGET_USER 不在 wheel 组，sudo 可能失败。" >&2
fi

echo "==> 验证 sudo 权限"
sudo -v

echo
echo "[1/10] 安装基础工具并启用 EPEL / CRB / COPR 仓库"
sudo dnf install -y epel-release dnf-plugins-core
sudo dnf install -y wget curl git gzip unzip tar ca-certificates
sudo dnf config-manager --set-enabled crb
sudo dnf copr enable -y yalter/niri
sudo dnf copr enable -y avengemedia/danklinux
sudo dnf copr enable -y avengemedia/dms
sudo dnf copr enable -y lumarel/ghostty
sudo dnf copr enable -y lihaohong/yazi
sudo dnf install -y "https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm"

echo
echo "[2/10] 安装 niri / DMS / ghostty / yazi / 显卡固件与运行时"
sudo dnf install -y \
    niri dms accountsservice \
    amd-gpu-firmware \
    mesa-dri-drivers mesa-vulkan-drivers mesa-libEGL mesa-libgbm \
    dbus-daemon polkit \
    pipewire pipewire-pulseaudio wireplumber \
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk \
    xwayland-satellite \
    google-noto-sans-cjk-sc-fonts dejavu-sans-mono-fonts \
    ghostty zsh yazi \
    file ffmpeg 7zip jq poppler-utils fd-find ripgrep fzf resvg ImageMagick wl-clipboard xclip \
    greetd greetd-selinux dms-greeter \
    flatpak ibus ibus-gtk3 ibus-gtk4

# 字体：使用 Maple Mono Normal NL NF CN，保留 JetBrainsMono Nerd Font 作为备用
mkdir -p "${HOME}/.local/share/fonts"
if [[ ! -f "${HOME}/.local/share/fonts/maple-mono/MapleMonoNormalNL-NF-CN-Regular.ttf" ]]; then
    echo "    下载 Maple Mono Normal NL NF CN"
    tmpdir="$(mktemp -d)"
    mkdir -p "${HOME}/.local/share/fonts/maple-mono"
    curl -fL --retry 3 -o "${tmpdir}/MapleMono.zip" \
        "https://github.com/subframe7536/maple-font/releases/download/v7.9/MapleMonoNormalNL-NF-CN-unhinted.zip"
    unzip -q -o "${tmpdir}/MapleMono.zip" \
        -d "${HOME}/.local/share/fonts/maple-mono"
    rm -rf "$tmpdir"
fi

# Yazi 官方推荐的额外依赖：zoxide 与 Nerd Font
mkdir -p "${HOME}/.local/bin"
if [[ ! -x "${HOME}/.local/bin/zoxide" ]]; then
    echo "    下载 zoxide 0.11.0"
    tmpdir="$(mktemp -d)"
    curl -fL --retry 3 -o "${tmpdir}/zoxide.tar.gz" \
        "https://github.com/ajeetdsouza/zoxide/releases/download/v0.11.0/zoxide-0.11.0-x86_64-unknown-linux-musl.tar.gz"
    tar -xzf "${tmpdir}/zoxide.tar.gz" -C "$tmpdir"
    install -m 0755 "${tmpdir}/zoxide" "${HOME}/.local/bin/zoxide"
    rm -rf "$tmpdir"
fi

if [[ ! -f "${HOME}/.local/share/fonts/nerd-fonts/JetBrainsMono/JetBrainsMonoNerdFont-Regular.ttf" ]]; then
    echo "    下载 JetBrainsMono Nerd Font"
    tmpdir="$(mktemp -d)"
    mkdir -p "${HOME}/.local/share/fonts/nerd-fonts/JetBrainsMono"
    curl -fL --retry 3 -o "${tmpdir}/JetBrainsMono.zip" \
        "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip"
    unzip -q -o "${tmpdir}/JetBrainsMono.zip" \
        -d "${HOME}/.local/share/fonts/nerd-fonts/JetBrainsMono"
    rm -rf "$tmpdir"
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f >/dev/null 2>&1 || true
    fi
fi

echo
echo "[3/10] 将 $TARGET_USER 加入 video / render 组"
for group in video render; do
    if getent group "$group" >/dev/null; then
        sudo usermod -aG "$group" "$TARGET_USER"
    else
        echo "警告: 系统中没有 $group 组，跳过" >&2
    fi
done

echo
echo "[4/10] 部署 niri + DMS + ghostty 基础配置"
if [[ -f "${HOME}/.config/niri/config.kdl" ]]; then
    echo "    检测到已有 niri 配置，dms setup 会自动创建时间戳备份"
fi
dms setup headless --compositor niri --terminal ghostty --force

echo
echo "[5/10] 安装并配置中文输入法（Fcitx5 Flatpak + IBus 桥接）"
# Rocky Linux 10 / EL10 软件源目前没有 fcitx5，使用 Flatpak 版本
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y flathub org.fcitx.Fcitx5 org.fcitx.Fcitx5.Addon.ChineseAddons
flatpak install --user -y flathub com.google.Chrome

NIRI_CONFIG="${HOME}/.config/niri/config.kdl"
if [[ -f "$NIRI_CONFIG" ]]; then
    if ! grep -q 'XMODIFIERS' "$NIRI_CONFIG" && grep -q '^environment {' "$NIRI_CONFIG"; then
        sed -i '/^environment {/a\  XMODIFIERS "@im=fcitx"\n  GTK_IM_MODULE "wayland"\n  QT_IM_MODULE "wayland"\n  SDL_IM_MODULE "ibus"' "$NIRI_CONFIG"
    fi
    if ! grep -q 'http_proxy' "$NIRI_CONFIG" && grep -q '^environment {' "$NIRI_CONFIG"; then
        sed -i '/^environment {/a\  http_proxy "http://127.0.0.1:7890"\n  https_proxy "http://127.0.0.1:7890"\n  all_proxy "socks5h://127.0.0.1:7891"\n  ALL_PROXY "socks5h://127.0.0.1:7891"\n  no_proxy "localhost,127.0.0.1,::1"' "$NIRI_CONFIG"
    fi
fi

mkdir -p "${HOME}/.config/environment.d"
cat > "${HOME}/.config/environment.d/90-ibus.conf" <<'EOF'
XMODIFIERS=@im=fcitx
GTK_IM_MODULE=wayland
QT_IM_MODULE=wayland
SDL_IM_MODULE=ibus
EOF

FCITX_PROFILE="${HOME}/.var/app/org.fcitx.Fcitx5/config/fcitx5/profile"
if [[ ! -f "$FCITX_PROFILE" ]]; then
    mkdir -p "$(dirname "$FCITX_PROFILE")"
    cat > "$FCITX_PROFILE" <<'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=pinyin
Layout=

[Groups/0/Items/1]
Name=keyboard-us
Layout=

[GroupOrder]
0=Default
EOF
fi

# 让 DMS 等宿主程序可以通过 fcitx5-remote 查询/切换输入法
sudo tee /usr/local/bin/fcitx5-remote >/dev/null <<'EOF'
#!/bin/sh
exec flatpak run --command=fcitx5-remote org.fcitx.Fcitx5 "$@"
EOF
sudo chmod 0755 /usr/local/bin/fcitx5-remote

# 通过宿主 Wayland socket 启动 Flatpak Fcitx5，使其能使用 input-method-v2
sudo tee /usr/local/bin/fcitx5-flatpak >/dev/null <<'EOF'
#!/usr/bin/env python3
import os, socket

cmd = ["/usr/bin/flatpak", "run", "--branch=stable", "--arch=x86_64",
       "--command=/app/bin/fcitx5", "org.fcitx.Fcitx5"]
display = os.environ.get("WAYLAND_DISPLAY")
runtime = os.environ.get("XDG_RUNTIME_DIR")
if not display or not runtime:
    os.execv(cmd[0], cmd)

path = display if display.startswith("/") else os.path.join(runtime, display)
sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
try:
    sock.connect(path)
except OSError:
    os.execv(cmd[0], cmd)

os.set_inheritable(sock.fileno(), True)
env = os.environ.copy()
env["WAYLAND_SOCKET"] = str(sock.fileno())
os.execvpe(cmd[0], cmd, env)
EOF
sudo chmod 0755 /usr/local/bin/fcitx5-flatpak

mkdir -p "${HOME}/.config/autostart"
FCITX_DESKTOP="${HOME}/.local/share/flatpak/exports/share/applications/org.fcitx.Fcitx5.desktop"
if [[ -f "$FCITX_DESKTOP" ]]; then
    cp "$FCITX_DESKTOP" "${HOME}/.config/autostart/org.fcitx.Fcitx5.desktop"
    sed -i 's|^Exec=.*|Exec=/usr/local/bin/fcitx5-flatpak|' "${HOME}/.config/autostart/org.fcitx.Fcitx5.desktop"
    chmod 0644 "${HOME}/.config/autostart/org.fcitx.Fcitx5.desktop"
else
    echo "警告: 未找到 $FCITX_DESKTOP，Fcitx5 可能未正确安装" >&2
fi

echo
echo "[6/10] 安装 zsh + Oh My Zsh 及插件"
if [[ ! -d "${HOME}/.oh-my-zsh" ]]; then
    echo "    克隆 Oh My Zsh"
    git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "${HOME}/.oh-my-zsh"
fi
ZSH_CUSTOM="${HOME}/.oh-my-zsh/custom"
mkdir -p "${ZSH_CUSTOM}/plugins"
if [[ ! -d "${ZSH_CUSTOM}/plugins/zsh-autosuggestions" ]]; then
    git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions \
        "${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
fi
if [[ ! -d "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting" ]]; then
    git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting.git \
        "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
fi
if [[ ! -d "${ZSH_CUSTOM}/plugins/zsh-completions" ]]; then
    git clone --depth=1 https://github.com/zsh-users/zsh-completions \
        "${ZSH_CUSTOM}/plugins/zsh-completions"
fi
if [[ ! -d "${ZSH_CUSTOM}/plugins/zsh-history-substring-search" ]]; then
    git clone --depth=1 https://github.com/zsh-users/zsh-history-substring-search \
        "${ZSH_CUSTOM}/plugins/zsh-history-substring-search"
fi
if command -v chsh >/dev/null 2>&1 && grep -qx '/usr/bin/zsh' /etc/shells 2>/dev/null; then
    sudo chsh -s /usr/bin/zsh "$TARGET_USER" || true
fi

echo
echo "[7/10] 输入 Mihomo 订阅地址 / secret 并部署 dotfile 配置"
MIHOMO_ENV_FILE="${SCRIPT_DIR}/.config/mihomo/.env"
if [[ -f "$MIHOMO_ENV_FILE" ]]; then
    set -a
    # shellcheck disable=SC1090
    . "$MIHOMO_ENV_FILE"
    set +a
fi
MIHOMO_SUBSCRIPTION_URL="${MIHOMO_SUBSCRIPTION_URL:-}"
if [[ -z "$MIHOMO_SUBSCRIPTION_URL" ]]; then
    if [[ -t 0 ]]; then
        while [[ -z "$MIHOMO_SUBSCRIPTION_URL" ]]; do
            if ! IFS= read -r -s -p "请输入 Mihomo 订阅地址（输入不显示）: " MIHOMO_SUBSCRIPTION_URL; then
                echo
                echo "未读取到订阅地址" >&2
                exit 1
            fi
            echo
        done
    else
        echo "警告: 未提供 MIHOMO_SUBSCRIPTION_URL，配置文件将保留 __SUBSCRIPTION_URL__ 占位符" >&2
    fi
fi
MIHOMO_SECRET="${MIHOMO_SECRET:-}"
if [[ -z "$MIHOMO_SECRET" && -t 0 ]]; then
    IFS= read -r -s -p "请输入 Mihomo 控制面板 secret（留空自动生成）: " MIHOMO_SECRET || true
    echo
fi
if [[ -z "$MIHOMO_SECRET" ]]; then
    MIHOMO_SECRET="$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
fi

if [[ -d "${SCRIPT_DIR}/.config" ]]; then
    mkdir -p "${HOME}/.config"
    cp -a "${SCRIPT_DIR}/.config/." "${HOME}/.config/"
fi
if [[ -d "${SCRIPT_DIR}/.var/app/org.fcitx.Fcitx5/config" ]]; then
    mkdir -p "${HOME}/.var/app/org.fcitx.Fcitx5/config"
    cp -a "${SCRIPT_DIR}/.var/app/org.fcitx.Fcitx5/config/." \
        "${HOME}/.var/app/org.fcitx.Fcitx5/config/"
fi
if [[ -f "${SCRIPT_DIR}/.local/state/dms/session.json" ]]; then
    mkdir -p "${HOME}/.local/state/dms"
    cp "${SCRIPT_DIR}/.local/state/dms/session.json" "${HOME}/.local/state/dms/session.json"
fi
if [[ -d "${SCRIPT_DIR}/.local/share/wallpapers" ]]; then
    mkdir -p "${HOME}/.local/share/wallpapers"
    cp -a "${SCRIPT_DIR}/.local/share/wallpapers/." "${HOME}/.local/share/wallpapers/"
fi
if [[ -f "${SCRIPT_DIR}/.cache/dms/dms-colors.json" ]]; then
    mkdir -p "${HOME}/.cache/dms"
    cp "${SCRIPT_DIR}/.cache/dms/dms-colors.json" "${HOME}/.cache/dms/dms-colors.json"
fi
escaped_home_deploy="$(printf '%s' "$HOME" | sed -e 's/[\\&|]/\\&/g')"
for f in "${HOME}/.config/dms/settings.json" "${HOME}/.local/state/dms/session.json"; do
    if [[ -f "$f" ]]; then
        sed -i "s|__HOME__|${escaped_home_deploy}|g" "$f"
    fi
done
for f in .zshrc .zprofile .zshrc.pre-oh-my-zsh; do
    if [[ -f "${SCRIPT_DIR}/${f}" ]]; then
        cp "${SCRIPT_DIR}/${f}" "${HOME}/${f}"
    fi
done
if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
fi

MIHOMO_CONFIG="${HOME}/.config/mihomo/config.yaml"
if [[ -f "$MIHOMO_CONFIG" ]]; then
    if [[ -n "$MIHOMO_SUBSCRIPTION_URL" ]]; then
        escaped_url="$(printf '%s' "$MIHOMO_SUBSCRIPTION_URL" | sed -e 's/[\\&|]/\\&/g')"
        sed -i "s|__SUBSCRIPTION_URL__|${escaped_url}|g" "$MIHOMO_CONFIG"
    fi
    if [[ -n "$MIHOMO_SECRET" ]]; then
        escaped_secret="$(printf '%s' "$MIHOMO_SECRET" | sed -e 's/[\\&|]/\\&/g')"
        sed -i "s|__MIHOMO_SECRET__|${escaped_secret}|g" "$MIHOMO_CONFIG"
    fi
fi

if [[ -d "${SCRIPT_DIR}/etc/opt/chrome/policies/managed" ]]; then
    mkdir -p "${HOME}/Downloads"
    sudo install -d -m755 /etc/opt/chrome/policies/managed
    escaped_home="$(printf '%s' "$HOME" | sed -e 's/[\\&|]/\\&/g')"
    for policy in "${SCRIPT_DIR}/etc/opt/chrome/policies/managed"/*.json; do
        [[ -f "$policy" ]] || continue
        sed "s|__HOME__|${escaped_home}|g" "$policy" \
            | sudo tee "/etc/opt/chrome/policies/managed/$(basename "$policy")" >/dev/null
        sudo chmod 0644 "/etc/opt/chrome/policies/managed/$(basename "$policy")"
    done
fi

echo
echo "[8/10] 安装 mihomo 二进制、Geo 数据与 metacubexd 面板"
MIHOMO_DIR="${HOME}/.config/mihomo"
mkdir -p "$MIHOMO_DIR/ui"

if [[ ! -x "${MIHOMO_DIR}/clash-linux" ]] || ! "${MIHOMO_DIR}/clash-linux" -v 2>/dev/null | grep -q "${MIHOMO_VERSION#v}"; then
    echo "    下载 mihomo ${MIHOMO_VERSION}"
    tmpdir="$(mktemp -d)"
    curl -fL --retry 3 -o "${tmpdir}/mihomo.gz" \
        "https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/mihomo-linux-amd64-${MIHOMO_VERSION}.gz"
    gzip -dc "${tmpdir}/mihomo.gz" > "${MIHOMO_DIR}/clash-linux"
    chmod 0755 "${MIHOMO_DIR}/clash-linux"
    rm -rf "$tmpdir"
fi

if [[ ! -s "${MIHOMO_DIR}/Country.mmdb" ]]; then
    echo "    下载 Country.mmdb"
    curl -fL --retry 3 -o "${MIHOMO_DIR}/Country.mmdb" \
        "https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/country.mmdb"
fi

if [[ ! -s "${MIHOMO_DIR}/geosite.dat" ]]; then
    echo "    下载 geosite.dat"
    curl -fL --retry 3 -o "${MIHOMO_DIR}/geosite.dat" \
        "https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/geosite.dat"
fi

if [[ ! -s "${MIHOMO_DIR}/ui/metacubexd/index.html" ]]; then
    echo "    下载 metacubexd 面板"
    tmpdir="$(mktemp -d)"
    curl -fL --retry 3 -o "${tmpdir}/metacubexd.zip" \
        "https://github.com/MetaCubeX/metacubexd/archive/refs/heads/gh-pages.zip"
    unzip -q "${tmpdir}/metacubexd.zip" -d "$tmpdir"
    rm -rf "${MIHOMO_DIR}/ui/metacubexd"
    mv "${tmpdir}"/metacubexd-* "${MIHOMO_DIR}/ui/metacubexd"
    rm -rf "$tmpdir"
fi

if systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user daemon-reload || true
    if [[ -f "$MIHOMO_CONFIG" ]] && grep -q '__SUBSCRIPTION_URL__' "$MIHOMO_CONFIG"; then
        echo "    警告: config.yaml 中订阅地址仍是占位符，跳过启动 mihomo.service" >&2
    else
        systemctl --user enable mihomo.service || true
        systemctl --user restart mihomo.service 2>/dev/null || systemctl --user start mihomo.service || true
    fi
fi

echo
echo "[9/10] 启用 dms.service 并配置 greetd + dms-greeter 图形登录界面"
dms systemd enable --compositor niri
sudo -v
DMS_PRIVESC=sudo dms-greeter enable -y
DMS_PRIVESC=sudo dms-greeter sync -y || echo "警告: dms-greeter sync 未完全成功，首次登录 DMS 后请重新运行 dms-greeter sync" >&2
sudo systemctl enable greetd.service >/dev/null 2>&1 || true
sudo systemctl set-default graphical.target >/dev/null 2>&1 || true

echo
echo "[10/10] 检查安装结果"
rpm -q niri dms ghostty amd-gpu-firmware >/dev/null
if ! ls /usr/lib/firmware/amdgpu/*.bin.xz >/dev/null 2>&1; then
    echo "警告: 未在 /usr/lib/firmware/amdgpu 找到固件，请检查 amd-gpu-firmware 安装。" >&2
fi
if [[ ! -e /dev/dri/renderD128 ]]; then
    echo "提示: 当前未发现 /dev/dri/renderD128，安装 GPU 固件后需要重启才会生效。"
fi
if niri validate --config "$NIRI_CONFIG" >/dev/null 2>&1; then
    echo "niri 配置校验通过"
else
    echo "警告: niri 配置校验失败，请检查 $NIRI_CONFIG" >&2
fi
if [[ -x "${MIHOMO_DIR}/clash-linux" ]]; then
    echo "mihomo 版本: $("${MIHOMO_DIR}/clash-linux" -v 2>&1 | head -n 1)"
fi

cat <<EOF

安装完成。

需要重启系统：
    sudo reboot

重启后：
  - 系统会进入 greetd + dms-greeter 图形登录界面，登录后进入 niri（DMS 主题同步）
  - 默认 shell 已切换为 zsh（Oh My Zsh，插件: git fzf zsh-autosuggestions zsh-completions zsh-history-substring-search extract web-search zsh-syntax-highlighting）
  - 在 tty 登录后直接运行: niri-session
  - 快捷键:
      Mod+T / Mod+Return  -> ghostty
      Mod+Space           -> DMS Spotlight
      Mod+A               -> DMS Control Center
      Mod+X               -> 电源菜单
      Mod+Shift+Slash     -> 快捷键面板
  - 中文输入法: Fcitx5（Flatpak），Ctrl+Space 切换中英文
  - mihomo:
      HTTP 代理  127.0.0.1:7890
      SOCKS 代理 127.0.0.1:7891
      控制面板   http://127.0.0.1:9898/ui
      服务管理   systemctl --user status mihomo.service
  - 若安装时未输入订阅地址，请编辑:
      ~/.config/mihomo/config.yaml
    把 __SUBSCRIPTION_URL__ 换成你的订阅地址，然后执行:
      systemctl --user restart mihomo.service

配置已保存到 dotfile:
  $SCRIPT_DIR
  $SCRIPT_DIR/.config/niri/config.kdl
  $SCRIPT_DIR/.config/niri/dms/*.kdl
  $SCRIPT_DIR/.config/ghostty/config
  $SCRIPT_DIR/.config/dms/settings.json
  $SCRIPT_DIR/.config/mihomo/config.yaml
  $SCRIPT_DIR/.config/systemd/user/mihomo.service
  $SCRIPT_DIR/.var/app/org.fcitx.Fcitx5/config/fcitx5/*
  $SCRIPT_DIR/.local/state/dms/session.json
  $SCRIPT_DIR/.cache/dms/dms-colors.json
  $SCRIPT_DIR/.zshrc
  $SCRIPT_DIR/.zprofile
  $SCRIPT_DIR/.zshrc.pre-oh-my-zsh
EOF
