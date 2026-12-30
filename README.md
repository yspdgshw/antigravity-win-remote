**English** | [简体中文](README.zh-CN.md)

# Antigravity Win Remote

**Tune native, proxy-less / air-gapped Windows machines (OS, CPU, and installed software) with Google Antigravity IDE — zero Remote SSH server, zero proxy on the target, and zero IDE overhead polluting CPU benchmarks.**

Instead of pushing a remote server onto Windows, keep **Antigravity IDE and all AI traffic 100% on your local workstation**, open a tiny local workspace folder with `.agents/rules/remote-win.md`, and let the agent drive the target natively over **passwordless, elevated Windows OpenSSH (`PowerShell 5.1`)**.

---

## Why Not Remote SSH or ATP?

If your remote machine is **native Windows** and has **no proxy / no Internet access**, the standard Linux remote workflow breaks down at three layers:

1. **Antigravity Remote SSH requires 64-bit Linux**: The built-in Remote SSH server bootstrap expects 64-bit Linux (`glibc 2.26+`, e.g., Ubuntu/Debian/RHEL). Native Windows hosts are not supported.
2. **Antigravity SSH Proxy (ATP) is Linux-only**: ATP works after Remote SSH connects by deploying `mgraftcp` (which relies on Linux `ptrace`) to route remote language-server traffic back through your local proxy. It cannot run on native Windows.
3. **Heavy IDEs pollute CPU tuning**: Even if you install an IDE directly on the target over RDP, editor processes, indexers, and language servers compete for cores, L3 cache, and context switches — skewing micro-benchmarks and profiling traces.

This workflow flips the architecture: **AI stays local, execution runs natively on the target.**

---

## Key Features

- **Zero proxy on the target host**: Every AI API call leaves from your local workstation; the target Windows machine can stay completely air-gapped.
- **Zero IDE overhead on the target CPU**: Nothing heavy is installed on the machine under test — ideal for CPU hotspot profiling, cache/NUMA tuning, and reproducible benchmarks.
- **Full OS, CPU & software tuning**: With an elevated Administrators SSH token (`High Mandatory Level`), the agent can inspect and tune `powercfg`, services, registry, affinity/NUMA, memory Large Pages, installed app configs (`.ini/.json/.xml/.conf`), and CLI profilers.
- **One-command setup scripts**: Includes `enable-openssh-server.ps1` (target), `setup-remote-win.ps1` (local — handles the `administrators_authorized_keys` ACL trap automatically), and `mount-smb-share.ps1` (optional source editing share).
- **Safety guardrails built into `.agents/rules`**: Enforces backup-before-edit (`.bak` / `reg export`), protects `sshd` / TCP `22` / primary NIC / RDP (`TermService`), and requires confirmation before high-risk OS changes.
- **UTF-8 & PowerShell 5.1 aware**: Prevents GBK mojibake and avoids unsupported Bash/pwsh 7 `&&`/`||` syntax errors.

---

## Architecture

![Antigravity Win Remote Architecture](docs/architecture-en.svg)

---

## Approach Comparison

| Approach | Target Needs Proxy? | Works on Native Windows? | CPU Benchmark Cleanliness | Best For |
| --- | :---: | :---: | :---: | --- |
| **Local Antigravity IDE + Elevated OpenSSH + Rules** *(This repo)* | **No** | **Yes** | **Excellent (zero IDE on target)** | Air-gapped Windows, CPU / OS / software tuning |
| WSL2 (Ubuntu) + Remote SSH / ATP | No (via ATP) | Partial (Linux guest only) | Good | Linux workloads hosted inside Windows |
| Manual `ssh -R` reverse proxy + `agy` CLI | Temporary tunnel | Yes | Good (lightweight CLI) | When the agent must run directly on target PowerShell |
| RDP + Antigravity IDE on target | Yes (or `ssh -R`) | Yes | Poor (IDE steals CPU/cache) | One-off interactive GUI software checks |

---

## What You Can & Cannot Tune

- **Directly supported via elevated SSH (90%+ of workflows)**:
  - **Windows OS tuning**: `powercfg` (Ultimate Performance, Core Parking), registry tweaks, disabling background services/tasks, Large Pages, network/disk I/O parameters, system/process ETW traces.
  - **CPU & performance tuning**: native local-SSD builds & benchmarks, Intel VTune CLI, AMD uProf CLI, Windows WPR/ETW + `wpaexporter`, MSVC `dumpbin /disasm` & `/Qvec-report`.
  - **Installed software tuning**: reading/editing configs under `Program Files`, `ProgramData`, `AppData`, adjusting service flags, CPU affinity / priority / NUMA pinning, log inspection.
- **Requires manual cooperation**:
  - **Pure GUI-only software** (no CLI/config/registry interface): SSH runs in Session 0 without a desktop — use RDP (`mstsc`) for the click-only step.
  - **BIOS / UEFI settings** (HT, C-States, turbo lock, XMP/memory timings): configure in BIOS or via BMC/IPMI/iDRAC.
  - **Self-protected security software / interactive installers**: confirm manually in RDP.

---

## Requirements

- **Local workstation**: Windows 10/11 with Antigravity IDE, OpenSSH client (`ssh`, `scp`, `ssh-keygen`), and your normal Internet / proxy access.
- **Target machine**: Native Windows 10/11 or Windows Server on a reachable LAN, using an account in the `Administrators` group (or pass `-StandardUser` if not admin).

> **Security**: This repository contains **zero** real IPs, credentials, hostnames, SSH keys, or logs. Local personalized rule files and pulled `.csv`/`.etl`/`.bak`/`.reg` outputs are excluded by `.gitignore`.

---

## Quick Start (3 Steps)

### Step 1: Enable OpenSSH Server on the target Windows machine

Open **Administrator PowerShell** on the target Windows machine and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\enable-openssh-server.ps1
```

This installs `OpenSSH.Server`, starts `sshd` (Automatic), adds the inbound Firewall rule for TCP port `22`, and sets `DefaultShell` to Windows PowerShell 5.1.

### Step 2: Set up passwordless elevated SSH + local workspace

Run on your **local workstation** (replace `192.168.1.50` and `winadmin` with your target IP and username):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-remote-win.ps1 `
    -TargetHost 192.168.1.50 `
    -TargetUser winadmin `
    -Alias win-target `
    -WorkspaceDir "$env:USERPROFILE\Desktop\win-tuning" `
    -Lang en
```

The script automatically:
1. Generates an `ed25519` keypair if missing (`~/.ssh/id_ed25519`).
2. Uploads the public key into `C:\ProgramData\ssh\administrators_authorized_keys` and applies the strict `icacls` permissions (`Administrators:F`, `SYSTEM:F`, inheritance removed).
3. Sets remote `HKLM\SOFTWARE\OpenSSH\DefaultShell` to PowerShell 5.1.
4. Backs up `~/.ssh/config` and adds the `Host win-target` entry.
5. Verifies passwordless `ssh win-target` login, PowerShell version, and `High Mandatory Level` (`S-1-16-12288`) elevation.
6. Generates `<WorkspaceDir>\.agents\rules\remote-win.md` from the template.

> **Manual alternative**: See [`templates/ssh-config.example`](templates/ssh-config.example) and [`templates/.agents/rules/remote-win.md.example`](templates/.agents/rules/remote-win.md.example).

### Step 3: Open the local workspace folder in Antigravity IDE

**Do not click Remote SSH.** Simply open your local folder (e.g., `Desktop\win-tuning`) as the active workspace in Antigravity IDE and start chatting. The agent automatically loads `.agents/rules/remote-win.md` and executes all target operations through `ssh win-target`.

*(Optional)* If you also need to edit source files heavily on the target, mount the shared folder to `Z:` for editing only:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\mount-smb-share.ps1 `
    -TargetHost 192.168.1.50 `
    -ShareName project `
    -TargetUser winadmin
```

---

## CPU & Software Tuning Closed Loop

Example prompt inside Antigravity IDE:

> "Baseline the remote Windows host: CPU topology, active `powercfg` scheme, top CPU-consuming processes, and the config path for `<service-name>`. Save the summary in this workspace before proposing any changes."

Typical CLI profiling commands the agent can invoke remotely over SSH:

```powershell
# Intel VTune CLI hotspots exported as CSV
vtune -collect hotspots -result-dir C:\bench\r01 -- C:\bench\app.exe
vtune -report hotspots -result-dir C:\bench\r01 -format csv -report-output C:\bench\r01.csv

# AMD uProf CLI
AMDuProfCLI collect --config tbp -o C:\bench\uprof_r01 C:\bench\app.exe
AMDuProfCLI report -i C:\bench\uprof_r01

# Windows built-in WPR/ETW CPU trace (open .etl locally in WPA — zero target noise)
wpr -start CPU -filemode
# ... run workload ...
wpr -stop C:\bench\cpu_trace.etl

# Check active power plan & CPU topology
powercfg /getactivescheme
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed
```

---

## Windows OpenSSH Pitfalls & Solutions

| Pitfall | Cause | Fix |
| --- | --- | --- |
| Password prompt persists after adding `~/.ssh/authorized_keys` | Windows OpenSSH ignores user `authorized_keys` for Administrators | Put the key in `C:\ProgramData\ssh\administrators_authorized_keys` |
| Still prompts for password after editing `administrators_authorized_keys` | Loose NTFS ACLs | Run `icacls C:\ProgramData\ssh\administrators_authorized_keys /inheritance:r /grant Administrators:F /grant SYSTEM:F` |
| Chinese / CJK output appears garbled (``) | Remote console defaults to GBK | Prefix commands with `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;` |
| `&&` or `||` fails with a syntax error | Remote default shell is Windows PowerShell 5.1 | Use `;` and check `$LASTEXITCODE` or `$?` |
| Benchmark numbers look unusually slow | Running builds/benchmarks over SMB (`Z:\`) | Edit on `Z:\` only; always compile and run benchmarks on the target's local SSD path over SSH |

---

## Repository Structure

```text
├── README.md
├── README.zh-CN.md
├── LICENSE
├── .gitignore
├── docs/
│   ├── architecture-en.svg           # Dual-plane architecture diagram (English)
│   └── architecture-zh.svg           # Dual-plane architecture diagram (Chinese)
├── scripts/
│   ├── enable-openssh-server.ps1     # Target: install/start sshd, Firewall :22, PS 5.1 default shell
│   ├── setup-remote-win.ps1          # Local: keypair, admin ACL, ~/.ssh/config, workspace init
│   └── mount-smb-share.ps1           # Optional: mount/unmount SMB share (editing only)
└── templates/
    ├── ssh-config.example            # Sanitized ~/.ssh/config snippet
    └── .agents/rules/
        ├── remote-win.md.example         # Workspace agent rules template (English)
        └── remote-win.zh-CN.md.example   # Workspace agent rules template (Chinese)
```

---

## License

Licensed under the [MIT License](LICENSE).

Copyright © 2026 shw. All rights reserved.
