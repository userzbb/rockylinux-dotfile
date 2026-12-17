# Rocky Linux Niri / DMS Dotfiles

适用于 Rocky Linux 10 / EL10 的个人桌面配置与一键安装脚本，包含：

- [niri](https://github.com/YaLTeR/niri) 滚动平铺 Wayland 合成器
- [DMS（Dux Modular Shell）](https://github.com/duxlabs-dev/dux-shell)
- [ghostty](https://ghostty.org/) 终端
- [Fcitx5](https://fcitx-im.org/) 中文输入法（Flatpak）
- [mihomo](https://github.com/MetaCubeX/mihomo) TUN 透明代理与 metacubexd 面板
- [yazi](https://yazi-rs.github.io/) 终端文件管理器
- [Oh My Zsh](https://ohmyz.sh/) 及常用插件
- greetd + dms-greeter 图形登录界面
- EL10 AMD 核显固件配置

## 仓库结构

```text
.dotfile/
├── install-niri.sh                 # Rocky Linux 10 最小系统安装脚本
├── .zshrc / .zprofile              # Zsh + Oh My Zsh 配置
├── .config/
│   ├── niri/                       # niri 配置 + DMS 生成的配置
│   ├── dms/settings.json           # DMS 设置
│   ├── ghostty/                    # Ghostty 配置与 DMS 主题
│   ├── yazi/                       # Yazi 配置与 Catppuccin Mocha 主题
│   ├── mihomo/config.yaml          # 通用 mihomo 配置模板
│   ├── systemd/user/mihomo.service # mihomo 用户服务
│   ├── environment.d/              # Fcitx5 / IBus 环境变量
│   ├── autostart/                  # Fcitx5 自启动
│   ├── gtk-3.0 / gtk-4.0 / alacritty/  # DMS 生成的主题
│   └── ...
├── .local/state/dms/session.json   # greeter 同步使用的 DMS 状态
├── .local/share/wallpapers/konata-izumi-qe.jpg  # 桌面与锁屏壁纸
├── .cache/dms/dms-colors.json      # greeter 同步使用的 DMS 配色
├── .var/app/org.fcitx.Fcitx5/      # Fcitx5 Flatpak 配置
└── etc/opt/chrome/policies/managed/downloads.json  # Flatpak Chrome 下载目录策略
```

## 环境要求

- Rocky Linux 10（或其他兼容 EL10）x86_64 最小安装，并且可以联网
- 使用 `wheel` 组中的普通用户执行，脚本需要 `sudo` 权限
- 默认按 AMD GPU 配置（脚本会安装 `amd-gpu-firmware`）
  - Intel 显卡还需要安装 `intel-gpu-firmware`
  - NVIDIA 显卡需要 RPM Fusion nonfree 和 NVIDIA 驱动，本脚本不包含
- 运行脚本前不需要显示管理器；脚本会自动安装并配置 `greetd + dms-greeter`
- 建议在可交互终端中运行，因为脚本和 `dms-greeter` 会提示输入 sudo 密码

## 安装方法

将整个仓库复制到目标用户的 `~/.dotfile`：

```bash
# 在目标机器上直接克隆：
git clone https://github.com/userzbb/rockylinux-dotfile.git ~/.dotfile

# 或者从其他机器复制整个目录（包含隐藏文件）：
rsync -a /path/to/.dotfile/ user@target:~/.dotfile/
```

然后以普通用户运行安装脚本：

```bash
cd ~/.dotfile
chmod +x install-niri.sh
./install-niri.sh
```

安装过程中会要求输入：

1. **Mihomo 订阅地址**：需要手动输入，不会提交到公开仓库
2. **Mihomo 控制面板 secret**：可以直接回车，由脚本自动生成随机值

也可以通过环境变量非交互传入：

```bash
MIHOMO_SUBSCRIPTION_URL='https://example.com/sub' \
MIHOMO_SECRET='your-secret' \
./install-niri.sh
```

安装完成后重启：

```bash
sudo reboot
```

系统会进入 greetd + dms-greeter 图形登录界面，输入密码登录后进入 niri。

## 脚本执行内容

1. 安装基础工具（`wget`、`curl`、`git`、`gzip`、`unzip`、`tar`、`ca-certificates`），启用 EPEL、CRB、RPM Fusion Free 和 COPR 仓库
2. 安装 niri、DMS、ghostty、zsh、yazi、ffmpeg、7zip、剪贴板工具、AMD GPU 固件、Flatpak、IBus 等依赖
3. 下载 zoxide、Maple Mono Normal NL NF CN（默认字体）和 JetBrainsMono Nerd Font（保留备用）
4. 运行 `dms setup` 生成 niri / DMS / ghostty 基础配置
5. 通过 Flatpak 安装 Fcitx5 + 中文输入法插件和 Google Chrome，使用宿主 Wayland socket 启动 Fcitx5 以启用原生 Wayland 输入法弹窗（光标附近跟随），并配置 IBus 回退、拼音配置和自启动
6. 安装 zsh、Oh My Zsh 及插件（`fzf`、`zsh-autosuggestions`、`zsh-completions`、`zsh-history-substring-search`、`zsh-syntax-highlighting`），初始化 zoxide，并把默认 shell 设置为 zsh
7. 提示输入 mihomo 订阅地址和 secret，部署 dotfile 并替换 `__SUBSCRIPTION_URL__` / `__MIHOMO_SECRET__`
8. 下载 mihomo 二进制、Geo 数据库和 metacubexd 面板，为二进制设置 `CAP_NET_ADMIN` / `CAP_NET_RAW` 能力，启用 TUN 模式的 `mihomo.service`
9. 启用 `dms.service`，配置 `greetd + dms-greeter`
10. 校验 niri 配置并输出安装结果

## 安全说明

- 这是一个公开仓库，请不要把真实的订阅地址、节点列表、API secret、token 或密码提交进去。
- 仓库里的 `mihomo/config.yaml` 只包含通用模板：
  - `__SUBSCRIPTION_URL__`
  - `__MIHOMO_SECRET__`
- 安装脚本会在部署时替换这些占位符。
- 本机正在使用的 `~/.config/mihomo/config.yaml` 不会被直接提交。
- 本地敏感配置保存在被 `.gitignore` 忽略的文件中：
  - `.config/mihomo/.env`：`MIHOMO_SUBSCRIPTION_URL` 和 `MIHOMO_SECRET`
  - `.config/mihomo/proxies.yaml`：缓存节点列表
  - `.config/mihomo/config.local.yaml`：可选本地完整配置
- `install-niri.sh` 会自动加载 `.config/mihomo/.env`，因此本机重装时不需要再次手动输入订阅地址和 secret。

## 使用说明

- 安装脚本会把 `~/.dotfile` 里的配置复制到 `~/.config`，当前不是符号链接管理。
- 首次设置时 `dms-greeter` 需要用户加入 `greeter` 组，重新登录后权限才会生效；如果主题不同步，可以执行：
  ```bash
  dms-greeter sync
  ```
- mihomo 的节点订阅会由 provider 自动刷新；如需手动更新，可重启 `mihomo.service`：
  ```bash
  systemctl --user restart mihomo.service
  ```
- 如果目标机器无法直连 GitHub，需要先准备代理，或者手动下载 mihomo / zoxide / Nerd Font。
- mihomo 使用 TUN 透明代理：
  - TUN 网卡：`Mihomo`
  - DNS 劫持：`any:53` / `tcp://any:53`，fake-ip 范围 `198.18.0.0/16`
  - 自动路由、自动检测出口网卡，保留局域网直连
  - 不再配置 `http_proxy` / `https_proxy` / `all_proxy` 等系统代理环境变量
  - 不再安装 Chrome 强制代理策略；Flatpak 版 Google Chrome 通过 `/etc/opt/chrome/policies/managed/downloads.json` 将下载目录设为 `~/Downloads`，需要重启 Chrome 后生效
  - 控制面板：`http://127.0.0.1:9898/ui`
- `mihomo` 二进制需要 `CAP_NET_ADMIN` 和 `CAP_NET_RAW` 才能创建 TUN 网卡；安装脚本已通过 `setcap` 自动设置。如果手动更新二进制，需要重新执行：
  ```bash
  sudo setcap cap_net_admin,cap_net_raw+ep ~/.config/mihomo/clash-linux
  ```
