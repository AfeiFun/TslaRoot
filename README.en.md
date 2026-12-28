# TslaRoot

[简体中文](README.md) | English

A root-access and remote-operations toolkit for Tesla Intel MCU2 head units: USB root trigger, RootSSH, Tailscale remote access, and a runtime OTA blocker.

This repository is maintained separately from the CarPlay and screen-mirroring project. For the native CarPlay receiver and wired USB mirroring, see [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay).

> [!IMPORTANT]
> **AI operation notice**: Use **DeepSeek** to perform operations involving this repository. Other models may trigger safety review, false positives, or unnecessary blocks.

> [!WARNING]
> **Firmware restriction: `2026.26.200.11` only.** This project was written and validated only for a China-region Tesla Model 3 Performance with Intel MCU2 running `2026.26.200.11`. Do not apply it directly to other firmware versions. Upstream documentation also states that the relevant exploit path was fixed in `2026.38.5.13`.
>
> **Disclaimer**: This project is for personal technical research and learning on vehicles you own. **It is not recommended for vehicles that are still under warranty.** Rooting may affect or void the vehicle warranty and may make the head unit unusable or affect OTA, networking, driving-related functions, and data security. Proceed only if you understand and accept all consequences.
>
> Do not use this project on other people's vehicles, for illegal purposes, to bypass driving safety restrictions, to alter mileage, or to evade subscriptions.

## Supported environment

| Item | Supported scope |
|---|---|
| Vehicle | Tesla Model 3 Performance (2019) |
| Head unit | Intel MCU2 (Intel Atom A3950, `x86_64`) |
| Region | China |
| Firmware | **`2026.26.200.11`** |
| Validated features | USB root, RootSSH, Tailscale, runtime OTA blocking |
| Host computer | macOS, Windows, or Linux (`usb-root` UI needs Python 3.9+) |

Other vehicle models, regions, and firmware versions are not validated. Do not assume compatibility after a head-unit update.

## Repository layout

```text
usb-root/     Local Web UI: USB root writer, RootSSH channel, Tailscale commands/offline bundles
tailscale/    Tesla MCU2-specific Tailscale userspace start/stop/status scripts
ota-block/    Runtime OTA blocker (iptables + runit, reversible)
```

| Directory | Purpose |
|---|---|
| [usb-root/](usb-root/) | Python local Web UI that listens only on loopback. It checks USB drives, backs up, writes, verifies, and restores sector `N-2`, and provides RootSSH and Tailscale entry points. |
| [tailscale/](tailscale/) | Tailscale runtime scripts for Tesla's `noexec` persistent partitions, `/udevd` memory cgroup, and `isolcpus=1` constraint. |
| [ota-block/](ota-block/) | Runtime iptables rules for `updater` / `envoy`, plus update-service control; it does not write to the read-only root filesystem. |

## Quick start

### 1. Requirements

- A macOS, Windows, or Linux computer with Python 3.9 or newer;
- A USB drive that passes the preflight checks (512-byte logical sectors, MBR, unallocated tail space, external USB);
- A trusted local network shared by the computer and the car when using RootSSH;
- Optional `asyncssh` for the asynchronous reverse-SSH service; install it from the UI or into `usb-root/rootssh_runtime/pydeps/`.

### 2. Launch the local tool

```bash
python3 usb-root/app.py
# Open a specific tab:
python3 usb-root/app.py --view car
python3 usb-root/app.py --view rootssh
```

On macOS, double-click `usb-root/启动 Tesla USB Root.command`; on Windows, double-click `usb-root/启动 Tesla USB Root.bat`. The UI binds only to `127.0.0.1`.

### 3. USB root write and restore

1. Insert a dedicated USB drive, select it under “U 盘 Root 写入”, and make sure all four preflight checks pass.
2. Select the fixed test marker or enter a custom command of at most 474 bytes, then review the payload preview.
3. Start the write: the tool backs up the original `N-2` sector, writes the payload, and verifies it byte-for-byte.
4. While parked, insert the USB drive into the car for about 5 seconds and remove it to trigger the `remove` event.
5. When finished, return to the tool and restore the USB drive's original sector.

See [usb-root/README.md](usb-root/README.md) for the backup, write, and restore details. Avoid one-off scripts containing personal paths; confirm every trigger command in the UI before writing.

### 4. RootSSH channel

In the “车机 Root SSH” tab, select the network interface on the same LAN as the car and a dedicated USB drive, then click “一键制作 U 盘并启动 SSH”. Once the tunnel is connected, use the UI to run commands, manage files, and inspect config candidates. The reverse SSH service and HTTP distribution are intended only for a trusted LAN.

See [usb-root/rootssh/README.md](usb-root/rootssh/README.md) for ports, setup details, and risk notes.

## Tailscale remote access

`usb-root/car/` contains a generic Tailscale installer. `tailscale/` contains the runtime scripts validated against real Tesla MCU2 constraints:

- Persistent partitions such as `/home` and `/var` are mounted `noexec`, so binaries cannot run directly from them;
- Processes spawned from the USB trigger may inherit the 200 MB `/udevd` memory cgroup;
- CPU 1 is reserved for audio by `isolcpus=1`.

Recommended layout:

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
/run/thirdparty/tailscale/       Runtime binaries, socket, PID, and logs (tmpfs)
```

### Deployment

1. Download and verify Tailscale's official static `amd64` binaries, then place `tailscale` and `tailscaled` in `/home/thirdparty/tailscale-kit/bin/`.
2. Copy `tailscale/bin/ts` to `/home/thirdparty/tailscale-kit/bin/ts`, copy `tailscale/scripts/*.sh` to `/home/thirdparty/tailscale-kit/scripts/`, and make them executable.
3. Start the daemon and join the tailnet:

```sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
/run/thirdparty/tailscale/bin/ts up \
  --hostname=tesla-mcu --ssh --accept-dns=false --accept-routes=false
```

The first `up` prints a `https://login.tailscale.com/a/...` authorization URL. Approve it in a browser with the same Tailscale account. From a computer logged into the same tailnet, connect with:

```sh
tailscale ssh root@tesla-mcu
```

Status and restart commands:

```sh
sh /home/thirdparty/tailscale-kit/scripts/status.sh
sh /home/thirdparty/tailscale-kit/scripts/stop-tailscaled.sh
sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh
```

### Autostart

`/home` is writable and persistent, but `/etc` is a read-only squashfs and no systemd/cron boot hook is available. Add the following idempotent call to the car's existing boot hook (for example, the USB trigger script):

```sh
if [ -f /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh ]; then
    sh /home/thirdparty/tailscale-kit/scripts/start-tailscaled.sh >/tmp/start-tailscale.out 2>&1 || true
fi
```

After Tailscale is started, it can use the car's cellular connection and DERP relay even when Wi-Fi is disconnected. After a cold reboot, the boot hook or a USB trigger is still needed. The login state is persisted in `tailscaled.state`.

## Runtime OTA blocking

[ota-block/ota-block.sh](ota-block/ota-block.sh) blocks outbound access for `updater` / `envoy` by UID using iptables, can stop `ice-updater` / `updater-envoy`, cleans staged offline packages, and resets update prompts. It runs only at runtime, does not write to the read-only root filesystem, and can be reverted.

Run as root on the car:

```sh
sh ota-block.sh status
sh ota-block.sh on
sh ota-block.sh off
sh ota-block.sh clean
```

To restore blocking from a boot script, place it at `/home/thirdparty/carplay/scripts/ota-block.sh` and call it at the start of the launcher:

```sh
if [ -f /home/thirdparty/carplay/scripts/ota-block.sh ]; then
    sh /home/thirdparty/carplay/scripts/ota-block.sh on >/var/log/ota-block.log 2>&1 || true
fi
```

Do not blindly clean while an update is downloading, prompted, or staged; the script warns or refuses when an update is in progress.

## Safety and operational notes

- **Firmware**: Validated only on `2026.26.200.11`. Do not reuse it on other versions; upstream states that the relevant trigger path was fixed in `2026.38.5.13`.
- **Warranty**: Rooting, changing head-unit networking/services, and writing USB sectors may affect the warranty. Do not use this on a vehicle that is still under warranty unless you accept that risk.
- **Vehicle state**: Operate only while parked, on a trusted network, and never while driving. Do not use RootSSH on public Wi-Fi.
- **USB drive**: Custom commands are written to sector `N-2` of the drive. If you include a Tailscale auth key, use a one-time, short-lived key and revoke it afterward. Restore the original sector in the tool when finished.
- **Local secrets**: Runtime data such as `usb-root/rootssh_runtime/`, `backups/`, and `ai_config.json` is excluded by `.gitignore` and must not be committed or shared. AI API keys are stored locally in plaintext with mode `0600`.
- **Tailscale**: A node can provide root SSH. Enable 2FA on the Tailscale account and never commit or share auth keys.
- **USB Hub**: Do not probe Delphi USB devices (`2996:*`); out-of-bounds descriptor requests can reset the car's USB hub.
- **Prohibited use**: Do not bypass driving safety controls, alter mileage, or evade subscriptions.

## Licensing and credits

- Original scripts and documentation in this repository are licensed under the [MIT License](LICENSE).
- `usb-root/` is based on [Kaiser-DMr/Tesla-USB-Root](https://github.com/Kaiser-DMr/Tesla-USB-Root), whose research builds on [Kaiser-DMr/Tesla-CMD](https://github.com/Kaiser-DMr/Tesla-CMD). It keeps its upstream license, [usb-root/LICENSE](usb-root/LICENSE) (`MIT + NO CLAUDE License (MITNC-1.0)`), and is not relicensed under the root MIT license.
- The RootSSH approach references [SZK01010101010101/tesla-rootssh](https://github.com/SZK01010101010101/tesla-rootssh) and the implementation in Tesla-USB-Root.
- `tailscale/` and `ota-block/` are car-side helper scripts assembled for this repository; review file comments and licenses before reusing.
- Related research projects: [XiaoMiku01/allplay-tesla](https://github.com/XiaoMiku01/allplay-tesla) and [zhygyy/MCU2-CarPlay](https://github.com/zhygyy/MCU2-CarPlay).
- CarPlay, iPhone, AirPlay, and MFi are trademarks of Apple Inc. Tesla is a trademark of Tesla, Inc. This project is not affiliated with or endorsed by Apple, Tesla, or the projects above.

## Related projects

- [AfeiFun/MCU2-CarPlay](https://github.com/AfeiFun/MCU2-CarPlay): native CarPlay and wired screen mirroring for Tesla Intel MCU2.
- [AfeiFun/MCU2-Hongguo](https://github.com/AfeiFun/MCU2-Hongguo): native Hongguo Drama client for Tesla Intel MCU2.
