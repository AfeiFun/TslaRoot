# TslaRoot

面向 Tesla Intel MCU2（`x86_64`）车机的 Root 与远程运维工具集：U 盘 Root 触发、RootSSH、Tailscale 远程入口和运行时 OTA 拦截。

本仓库与 CarPlay / 屏幕投屏项目分开维护。CarPlay 接收端与 P 挡 USB 有线屏幕镜像见 [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay)。

> **来源与致谢**
>
> - [usb-root/](usb-root/) 的 U 盘 Root 写入、RootSSH 与 Tailscale 入口界面基于 [Kaiser-DMr/Tesla-USB-Root](https://github.com/Kaiser-DMr/Tesla-USB-Root)（其原理来自 [Kaiser-DMr/Tesla-CMD](https://github.com/Kaiser-DMr/Tesla-CMD)），保留上游许可证 `usb-root/LICENSE`，并包含本项目使用的 macOS 分区几何回退修正。
> - RootSSH 反向隧道方案参考了 [SZK01010101010101/tesla-rootssh](https://github.com/SZK01010101010101/tesla-rootssh) 与 Tesla-USB-Root 的实现思路。
> - [tailscale/](tailscale/) 是在 Tesla MCU2 的只读根文件系统、`noexec` 持久分区、`udevd` 内存 cgroup 与 `isolcpus=1` 约束下整理的车机运行脚本。
> - 相关研究项目：[XiaoMiku01/allplay-tesla](https://github.com/XiaoMiku01/allplay-tesla)、[zhygyy/MCU2-CarPlay](https://github.com/zhygyy/MCU2-CarPlay)。

> [!WARNING]
> 仅用于**本人车辆**和授权的安全研究。车机 Root 会绕过原厂安全边界，可能影响保修、OTA、网络、行车功能与个人信息安全。
>
> 根据上游说明，相关 `udev REMOVE_CMD` 执行路径在 `2026.38.5.13` 已修复；本项目只在自有的中国区 `2026.26.200.11` 车机上验证过，不代表所有固件都能使用。请只在驻车、可信环境下操作，不要把工具用于解锁行驶限制、里程、订阅或其他违规用途。

## 目录

```text
usb-root/     本地 Web UI：U 盘 Root 写入、RootSSH 通道、Tailscale 命令与离线包
tailscale/    Tesla MCU2 专用的 Tailscale userspace 启停与状态脚本
ota-block/    运行时 OTA 拦截脚本（iptables + runit，可逆）
```

### usb-root/

一个只监听本机回环地址的 Python Web UI，不依赖第三方库即可运行；反向 SSH 服务可选安装 `asyncssh`。

主要能力：

- **U 盘 Root 写入**：识别外置 U 盘，检查 512 字节扇区、MBR、尾部未分配空间，备份并写入整盘 `N-2` 扇区，写完逐字节回读校验，支持恢复原始扇区。
- **车机 RootSSH**：为同一局域网内的车机生成 `fixip.sh`，通过 U 盘触发启动独立 `sshd` 与反向隧道，随后可在界面中执行命令、读写文件、查看配置候选。
- **车机 Tailscale 入口**：生成 Tailscale 安装命令、离线包和诊断命令；适合车机临时可联网或离线导入二进制。

快速启动：

```bash
python3 usb-root/app.py
# 直接进入指定标签：
python3 usb-root/app.py --view car
python3 usb-root/app.py --view rootssh
```

macOS 可双击 `usb-root/启动 Tesla USB Root.command`，Windows 可双击 `usb-root/启动 Tesla USB Root.bat`。详细说明见 [usb-root/README.md](usb-root/README.md)、[usb-root/rootssh/README.md](usb-root/rootssh/README.md) 和 [usb-root/car/README.md](usb-root/car/README.md)。

## Tesla MCU2 的 Tailscale 运行脚本

`usb-root/car/` 包含通用 Tailscale 安装器；但 Tesla MCU2 的实际情况是：

- `/home`、`/var` 等持久分区挂载为 `noexec`，二进制不能直接在持久目录执行；
- 从 U 盘触发时可能继承 `/udevd` 的 200 MB memory cgroup；
- `isolcpus=1` 留给音频服务，不应占用 CPU 1。

`tailscale/` 因此提供了可直接部署到车机的脚本：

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
2. 把本仓库 `tailscale/bin/ts` 复制到 `/home/thirdparty/tailscale-kit/bin/ts`，把 `tailscale/scripts/*.sh` 复制到 `/home/thirdparty/tailscale-kit/scripts/`，并设置可执行权限。
3. 在车机启动守护进程并加入 tailnet：

```sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
/run/thirdparty/tailscale/bin/ts up \
  --hostname=tesla-mcu --ssh --accept-dns=false --accept-routes=false
```

首次 `up` 会打印 `https://login.tailscale.com/a/...` 链接，在浏览器中用同一 Tailscale 账号批准。随后可用：

```sh
tailscale ssh root@tesla-mcu
```

查看状态：

```sh
sh /home/thirdparty/tailscale-kit/scripts/status.sh
```

停止或重启：

```sh
sh /home/thirdparty/tailscale-kit/scripts/stop-tailscaled.sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
```

### 开机自启

`/home` 是可写持久的，但 `/etc` 是只读 squashfs，且系统没有可用的 systemd / cron 自启位。把以下调用加到车机现有的 U 盘启动脚本（或其他持久化启动钩子）中即可：

```sh
if [ -f /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh ]; then
    sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh >/tmp/start-tailscale.out 2>&1 || true
fi
```

`start-tailscaled.sh` 是幂等的，重复调用不会重启已经在运行的进程。断网时 Tailscale 会走车机蜂窝网络和 DERP 中继，不需要 Mac 与车机处于同一 Wi‑Fi；车机休眠后进程保持，冷重启后需由启动钩子或再次插入 U 盘触发。

## OTA 拦截

[ota-block/ota-block.sh](ota-block/ota-block.sh) 是运行时脚本，不写入只读系统分区。它通过 iptables 按 UID 阻断 `updater` / `envoy` 外网访问，并可停止 `ice-updater` / `updater-envoy`、清理已暂存离线包和复位升级提示。

在车机上以 root 执行：

```sh
sh ota-block.sh status
sh ota-block.sh on
sh ota-block.sh off
sh ota-block.sh clean
```

如需在启动 CarPlay 时一并恢复拦截，可把它放到 `/home/thirdparty/carplay/scripts/ota-block.sh`，并在启动脚本开头调用：

```sh
if [ -f /home/thirdparty/carplay/scripts/ota-block.sh ]; then
    sh /home/thirdparty/carplay/scripts/ota-block.sh on >/var/log/ota-block.log 2>&1 || true
fi
```

升级前请先确认车辆当前升级状态；`ota-block.sh on` 在检测到正在升级或已暂存离线包时会给出警告或拒绝清理。

## 使用流程概览

1. 准备一张符合预检条件的 U 盘，并在工具中先备份其原始 `N-2` 扇区。
2. 选择「U 盘 Root 写入」写入单次触发命令，或选择「车机 Root SSH」一键制作联合触发盘。
3. 驻车后把 U 盘插入车机 USB 口约 5 秒再拔出，等待 root 命令执行。
4. 需要长期远程入口时，在车机上安装并启动 `tailscale/`；之后使用 `tailscale ssh root@tesla-mcu`。
5. 调试结束后在工具中恢复 U 盘原始扇区；不要保留含敏感 auth key 的 U 盘。

## 安全说明

- **仅限自有车辆**：Root 权限可以修改车机系统、网络、显示、蓝牙与车辆配置，误操作可能导致车机不可用或影响行车安全。
- **U 盘扇区**：自定义命令会写入 U 盘尾部 `N-2` 扇区；如果命令中包含 Tailscale auth key，使用一次性、短有效期 key，并在使用后撤销。恢复原扇区前不要把 U 盘交给他人。
- **RootSSH**：HTTP 分发只在电脑所选局域网网卡上监听 `8000`，反向 SSH 只在 `2222` 监听并限制端口转发目标；不要在公共 Wi‑Fi 或不可信网络中使用。
- **本地密钥**：`rootssh_runtime/`、`backups/`、`ai_config.json` 等运行时数据已被 `.gitignore` 排除，不要手动提交。`ai_config.json` 中的 API Key 为明文，权限为 `0600`。
- **Tailscale**：`tailscale status` 中的节点可提供 root SSH；请开启账号 2FA，不要共享节点或公开 auth key。Tailscale 进程为了兼容性只在 CPU `0,2,3` 上运行并移到 root memory cgroup，注意不要和音频服务抢占资源。
- **不要探测 Delphi USB Hub（`2996:*`）**：越界描述符请求可能导致车机 USB Hub 复位。
- **不要解除安全限制**：本项目不提供也不鼓励绕过行驶限制、车速联锁、订阅、里程记录或原厂安全机制。

## 许可证与来源

- 本仓库原创脚本与文档采用 [MIT License](LICENSE)。
- `usb-root/` 第三方组件沿用上游 [Kaiser-DMr/Tesla-USB-Root](https://github.com/Kaiser-DMr/Tesla-USB-Root) 的许可证，全文见 [usb-root/LICENSE](usb-root/LICENSE)（`MIT + NO CLAUDE License (MITNC-1.0)`），不按根目录 MIT 许可证再授权。
- `tailscale/` 与 `ota-block/` 中的脚本为本仓库整理的车机运行辅助脚本；引用、修改或再分发前请阅读对应目录中的许可证与文件注释。
- CarPlay、iPhone、AirPlay、MFi 是 Apple Inc. 的商标，Tesla 是 Tesla, Inc. 的商标；本项目与 Apple、Tesla 及上述开源项目均无从属或背书关系。

## 相关项目

- [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay)：Tesla Intel MCU2 原生 CarPlay 与有线屏幕镜像。
- [Kaiser-DMr/Tesla-USB-Root](https://github.com/Kaiser-DMr/Tesla-USB-Root)：U 盘 Root 与 RootSSH 工具上游。
- [SZK01010101010101/tesla-rootssh](https://github.com/SZK01010101010101/tesla-rootssh)：RootSSH 方案参考。
- [XiaoMiku01/allplay-tesla](https://github.com/XiaoMiku01/allplay-tesla)：MCU2 车机相关研究。
