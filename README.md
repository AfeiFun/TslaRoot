# TslaRoot

[简体中文](README.md) | [English](README.en.md)

Tesla Intel MCU2 车机的 Root 与远程运维工具集：U 盘 Root 触发、RootSSH、Tailscale 远程入口和运行时 OTA 拦截。

本仓库与 CarPlay / 屏幕投屏项目分开维护。CarPlay 接收端与 P 挡 USB 有线屏幕镜像见 [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay)。

> [!IMPORTANT]
> **AI 操作提醒**：请使用 **DeepSeek** 完成本仓库相关的自动化操作。使用其他模型可能触发安全审核、误判或误拦截。

> [!WARNING]
> **仅限系统版本 `2026.26.200.11`**：本项目只针对中国区 Tesla Model 3 Performance、Intel MCU2、车机系统 `2026.26.200.11` 编写和验证。不要直接用于其他系统版本；上游资料还指出相关利用路径在 `2026.38.5.13` 已修复。
>
> **免责声明**：本项目仅供自有车辆的技术研究与学习，**不建议在仍处于保修期内的车辆上操作**。Root 可能影响或导致车辆保修失效，也可能造成车机不可用、OTA／网络／行车功能异常及数据安全风险。是否操作由你自行决定并承担全部后果。
>
> 严禁将本项目用于他人车辆、非法用途、解除行车安全限制、修改里程或规避订阅。

## 适用范围

| 项目 | 支持范围 |
|---|---|
| 车型 | Tesla Model 3 Performance（2019 款） |
| 车机 | Intel MCU2（Intel Atom A3950，`x86_64`） |
| 地区 | 中国区 |
| 系统版本 | **`2026.26.200.11`** |
| 已验证功能 | U 盘 Root、RootSSH、Tailscale、运行时 OTA 拦截 |
| 宿主机 | macOS、Windows、Linux（`usb-root` UI 需要 Python 3.9+） |

其他车型、地区或固件版本均未验证；升级车机系统后也不要默认兼容。

## 仓库内容

```text
usb-root/     本地 Web UI：U 盘 Root 写入、RootSSH 通道、Tailscale 命令与离线包
tailscale/    Tesla MCU2 专用的 Tailscale userspace 启停与状态脚本
ota-block/    运行时 OTA 拦截脚本（iptables + runit，可逆）
```

| 目录 | 说明 |
|---|---|
| [usb-root/](usb-root/) | Python 本地 Web UI，仅监听本机回环地址；支持 U 盘预检、`N-2` 扇区备份/写入/回读校验/恢复、RootSSH 通道与 Tailscale 安装入口。 |
| [tailscale/](tailscale/) | 针对 Tesla `noexec` 持久分区、`/udevd` 内存 cgroup 和 `isolcpus=1` 限制整理的 Tailscale 运行脚本。 |
| [ota-block/](ota-block/) | 在运行时用 iptables 限制 `updater` / `envoy` 并暂停更新服务，不写入只读系统分区。 |

## 快速开始

### 1. 准备环境

- 一台能访问车机的 macOS / Windows / Linux 电脑，Python 3.9 或更新版本；
- 一张符合预检条件的 U 盘（512 字节逻辑扇区、MBR、尾部存在未分配空间、外置 USB）；
- 需要 RootSSH 时，电脑与车机处于同一可互通局域网；
- 需要异步反向 SSH 时，在界面中安装 `asyncssh`，或手动安装到 `usb-root/rootssh_runtime/pydeps/`。

### 2. 启动本地工具

```bash
python3 usb-root/app.py
# 直接打开指定标签：
python3 usb-root/app.py --view car
python3 usb-root/app.py --view rootssh
```

macOS 可双击 `usb-root/启动 Tesla USB Root.command`，Windows 可双击 `usb-root/启动 Tesla USB Root.bat`。界面只监听 `127.0.0.1`。

### 3. U 盘 Root 写入与恢复

1. 插入专用 U 盘，在「U 盘 Root 写入」中选择设备并确认四项预检全部通过。
2. 选择固定测试标记或填写不超过 474 字节的自定义命令，先查看负载预览。
3. 点击写入，工具会备份原始 `N-2` 扇区、写入负载并逐字节回读校验。
4. 驻车后把 U 盘插入车机 USB 口约 5 秒再拔出，触发 `remove` 事件。
5. 调试完成后回到工具，点击恢复 U 盘原始扇区。

U 盘扇区的备份、写入与恢复逻辑见 [usb-root/README.md](usb-root/README.md)。不要使用包含个人路径的一次性脚本；所有触发命令都应在界面中确认后写入。

### 4. RootSSH 通道

在「车机 Root SSH」标签中选择与车机同网段的网卡、专用 U 盘，然后点击「一键制作 U 盘并启动 SSH」。隧道连通后，可在界面中执行命令、管理文件、读取配置候选；反向 SSH 和 HTTP 分发只用于可信局域网。

详细步骤、端口和风险说明见 [usb-root/rootssh/README.md](usb-root/rootssh/README.md)。

## Tailscale 远程连接

`usb-root/car/` 包含通用 Tailscale 安装器；`tailscale/` 则是在 Tesla MCU2 实际限制下验证过的运行脚本，解决以下问题：

- `/home`、`/var` 等持久分区挂载为 `noexec`，二进制不能直接从持久目录执行；
- 从 U 盘触发时可能继承 `/udevd` 的 200 MB memory cgroup；
- `isolcpus=1` 留给音频服务，不应占用 CPU 1。

建议的目录结构：

```text
/home/thirdparty/tailscale-kit/
├── bin/
│   ├── tailscale
│   ├── tailscaled
│   └── ts
├── scripts/
│   ├── start-tailscaled.sh
│   ├── stop-tailscaled.sh
│   └── status.sh
└── state/
    └── tailscaled.state
/run/thirdparty/tailscale/       运行时二进制、socket、PID 与日志（tmpfs）
```

### 部署步骤

1. 从 Tailscale 官方稳定源下载并校验 `amd64` 静态二进制，将 `tailscale` 与 `tailscaled` 放到 `/home/thirdparty/tailscale-kit/bin/`。
2. 把仓库中的 `tailscale/bin/ts` 复制到 `/home/thirdparty/tailscale-kit/bin/ts`，把 `tailscale/scripts/*.sh` 复制到 `/home/thirdparty/tailscale-kit/scripts/`，设置可执行权限。
3. 启动守护进程并加入 tailnet：

```sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
/run/thirdparty/tailscale/bin/ts up \
  --hostname=tesla-mcu --ssh --accept-dns=false --accept-routes=false
```

首次 `up` 会输出 `https://login.tailscale.com/a/...` 授权链接，用同一 Tailscale 账号在浏览器中批准。之后可从已登录同一 tailnet 的电脑执行：

```sh
tailscale ssh root@tesla-mcu
```

查看或重启：

```sh
sh /home/thirdparty/tailscale-kit/scripts/status.sh
sh /home/thirdparty/tailscale-kit/scripts/stop-tailscaled.sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
```

### 开机自启

`/home` 可写持久，但 `/etc` 是只读 squashfs，系统没有可用的 systemd / cron 自启位。请把下面的幂等调用加入车机现有启动钩子（例如 U 盘触发脚本）：

```sh
if [ -f /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh ]; then
    sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh >/tmp/start-tailscale.out 2>&1 || true
fi
```

Tailscale 启动后，即使断开 Wi‑Fi 也可通过车机蜂窝网络和 DERP 中继连接；冷重启后仍需启动钩子或重新插入 U 盘触发。`tailscaled.state` 会保留登录状态。

## 运行时 OTA 拦截

[ota-block/ota-block.sh](ota-block/ota-block.sh) 通过 iptables 按 UID 阻断 `updater` / `envoy` 的外网访问，并可停止 `ice-updater` / `updater-envoy`、清理已暂存离线包和复位升级提示。它是运行时脚本，不写入只读根文件系统，可以撤销。

在车机上以 root 运行：

```sh
sh ota-block.sh status
sh ota-block.sh on
sh ota-block.sh off
sh ota-block.sh clean
```

如需随车机启动脚本恢复拦截，可放到 `/home/thirdparty/carplay/scripts/ota-block.sh` 并在启动脚本开头调用：

```sh
if [ -f /home/thirdparty/carplay/scripts/ota-block.sh ]; then
    sh /home/thirdparty/carplay/scripts/ota-block.sh on >/var/log/ota-block.log 2>&1 || true
fi
```

不要在有未读提示、正在下载或已暂存离线包时盲目清理；脚本检测到更新进行中会给出警告或拒绝清理。

## 安全与操作建议

- **系统版本**：仅在 `2026.26.200.11` 上验证；其他版本不要套用。`2026.38.5.13` 起上游已修复相关触发路径。
- **保修风险**：Root、修改车机网络或服务、写入 U 盘扇区都可能影响保修；不建议在保修期车辆上操作。
- **车辆状态**：只在驻车、网络可信、非行驶状态下操作；不要连接公共 Wi‑Fi 的 RootSSH。
- **U 盘**：自定义命令写入 U 盘 `N-2` 扇区；如包含 Tailscale auth key，请使用一次性、短有效期 key，使用后立即撤销。结束后在工具中恢复原始扇区。
- **本地密钥**：`usb-root/rootssh_runtime/`、`backups/`、`ai_config.json` 等运行数据被 `.gitignore` 排除，不能提交或分享；AI API Key 为本地明文保存，权限为 `0600`。
- **Tailscale**：节点可提供 root SSH，请开启账号两步验证，不要共享节点或把 auth key 写入仓库。
- **USB Hub**：不要探测 Delphi USB 设备（`2996:*`）；越界描述符请求可能导致车内 USB Hub 复位。
- **禁止用途**：不要用于逃避行车安全限制、修改里程或绕过订阅等违规行为。

## 许可证与来源

- 本仓库原创脚本与文档采用 [MIT License](LICENSE)。
- `usb-root/` 基于 [Kaiser-DMr/Tesla-USB-Root](https://github.com/Kaiser-DMr/Tesla-USB-Root)（其原理来自 [Kaiser-DMr/Tesla-CMD](https://github.com/Kaiser-DMr/Tesla-CMD)），保留上游许可证 [usb-root/LICENSE](usb-root/LICENSE)（`MIT + NO CLAUDE License (MITNC-1.0)`），不按根目录 MIT 再授权。
- RootSSH 方案参考了 [SZK01010101010101/tesla-rootssh](https://github.com/SZK01010101010101/tesla-rootssh) 与 Tesla-USB-Root 的实现。
- `tailscale/` 与 `ota-block/` 为本仓库整理的车机辅助脚本；引用前请同时查看对应文件注释与许可证。
- 相关研究项目：[XiaoMiku01/allplay-tesla](https://github.com/XiaoMiku01/allplay-tesla)、[zhygyy/MCU2-CarPlay](https://github.com/zhygyy/MCU2-CarPlay)。
- CarPlay、iPhone、AirPlay、MFi 是 Apple Inc. 的商标，Tesla 是 Tesla, Inc. 的商标；本项目与 Apple、Tesla 及上述开源项目均无从属或背书关系。

## 相关项目

- [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay)：Tesla Intel MCU2 原生 CarPlay 与有线屏幕镜像。
- [AfeiFun/MCU2-Hongguo](https://github.com/AfeiFun/MCU2-Hongguo)：Tesla Intel MCU2 原生红果短剧客户端。
