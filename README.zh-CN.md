[English](README.md) | **简体中文**

# Antigravity Win Remote

**用本机 Google Antigravity IDE 远程调优无梯子 / 纯内网的原生 Windows 主机（系统参数、CPU 性能、已安装软件）——对面免装 Remote SSH 服务端、免挂代理、零重型 IDE 进程污染被测 CPU。**

与其费劲往 Windows 上塞远端服务端，不如把 **Antigravity IDE 和所有 AI 请求 100% 留在本机**，在本机建一个带 `.agents/rules/remote-win.md` 的轻量调优工作区文件夹，让 Agent 通过**免密且带管理员提权的 Windows OpenSSH（`PowerShell 5.1`）**直接操作远端真机。

---

## 为什么不用 Remote SSH 或 ATP 插件？

当远端机器是**原生 Windows** 且**无法挂梯子 / 不通外网**时，原本用于 Linux 的远程链路会卡死在三个地方：

1. **Antigravity Remote SSH 仅支持 64 位 Linux**：内置的远端服务端部署脚本要求 64 位 Linux（`glibc 2.26+`，如 Ubuntu/Debian/RHEL），不支持原生 Windows 主机。
2. **Antigravity SSH Proxy（ATP）依赖 Linux 机制**：ATP 是在 Remote SSH 连上远端后部署 `mgraftcp`（基于 Linux `ptrace`）劫持远端语言服务流量并通过反向隧道回传本机代理，无法在原生 Windows 上运行。
3. **在被测机装重型 IDE 会污染 CPU 调优数据**：即便通过 RDP 直接在对面装 IDE，编辑器进程、代码索引和语言服务会抢核、污染 L3 Cache 和上下文切换，导致微基准测试与 Profiling 失真。

这个方案把思路反过来：**AI 和 IDE 全留本机，执行与采样全在远端原生完成。**

---

## 核心特点

- **对面完全免梯子**：所有 AI API 请求 100% 走本机代理/网络，目标 Windows 主机就算完全断外网也照样工作。
- **被测 CPU 零干扰**：不在目标机安装任何重型 IDE 或代理软件，适合 CPU 热点采样、缓存/NUMA 调优和可复现的压测。
- **覆盖系统、CPU 与已安装软件调优**：借助管理员提权 SSH Token（`High Mandatory Level`），Agent 可直接检查和修改 `powercfg`、系统服务、注册表、亲和性/NUMA、内存大页、软件配置（`.ini/.json/.xml/.conf`）及调用 CLI 采样器。
- **开箱即用脚本**：提供目标机 `enable-openssh-server.ps1`、本机 `setup-remote-win.ps1`（自动避开 `administrators_authorized_keys` 权限大坑）和可选源码盘挂载脚本 `mount-smb-share.ps1`。
- **内置 `.agents/rules` 安全红线**：改前必备份（`.bak` / `reg export`）、严禁碰 `sshd` / 22 端口 / 主网卡 / RDP（`TermService`）、高风险系统改动必须先列方案并经用户确认。
- **适配 PowerShell 5.1 与 UTF-8**：避免 GBK 中文乱码，以及 `&&`/`||` 在 PowerShell 5.1 下的语法报错。

---

## 架构与工作链路

![Antigravity 远程调优原生 Windows 架构链路图](docs/architecture-zh.svg)

---

## 方案对比

| 方案 | 对面需要梯子吗？ | 支持原生 Windows？ | CPU 调优数据干净度 | 适用场景 |
| --- | :---: | :---: | :---: | --- |
| **本机 Antigravity IDE + 提权 OpenSSH + 规则** *(本仓库)* | **不需要** | **完全支持** | **极佳（目标机零 IDE 进程）** | 纯内网 Windows、CPU / 系统 / 软件调优 |
| WSL2 (Ubuntu) + Remote SSH / ATP | 不需要（走 ATP） | 仅限 Linux 子系统 | 良好 | 主要跑在 WSL2 里的 Linux 任务 |
| 手动 `ssh -R` 反代 + `agy` CLI | 临时隧道借用 | 支持 | 良好（轻量终端） | 必须让 Agent 原生跑在远端 PowerShell |
| RDP 远程桌面 + 对面装 IDE | 需要（或 `ssh -R`） | 支持 | 较差（IDE 抢核污染缓存） | 临时操作纯 GUI 软件 |

---

## 能做什么 vs 不能做什么

- **可通过提权 SSH 直接完成（覆盖 90%+ 场景）**：
  - **Windows 系统调优**：`powercfg`（卓越性能、关闭 Core Parking）、注册表调优、关闭无用后台服务与计划任务、内存大页（Large Pages）、网络/磁盘 I/O 参数、系统/进程 ETW 采样。
  - **CPU 与性能调优**：远端本地 SSD 原生编译与压测、Intel VTune CLI、AMD uProf CLI、Windows WPR/ETW + `wpaexporter`、MSVC `dumpbin /disasm` 与向量化报告。
  - **已安装软件调优**：读写 `Program Files`、`ProgramData`、`AppData` 下的配置文件、调整启动参数、设置进程优先级与 CPU 亲和性 / NUMA 绑定、排查日志。
- **需要人工配合的边界**：
  - **纯 GUI 交互软件**（无 CLI / 配置文件 / 注册表接口）：SSH 位于 Session 0 无桌面会话，需要开 `mstsc` 远程桌面手点。
  - **BIOS / UEFI 硬件层设置**（关闭超线程、锁频、C-States、内存 XMP/时序）：需进 BIOS 或通过 BMC/IPMI/iDRAC 调整。
  - **带自保护的安全软件 / 强交互安装器**：需在 RDP 桌面手动确认。

---

## 环境要求

- **本机工作站**：Windows 10/11，已安装 Antigravity IDE、OpenSSH 客户端（`ssh`、`scp`、`ssh-keygen`），且本机可正常访问 AI 服务（有代理或直连）。
- **目标主机**：局域网可达的原生 Windows 10/11 或 Windows Server，登录账号建议属于 `Administrators` 组（普通用户也可传 `-StandardUser`）。

> **安全说明**：仓库中**不包含**任何真实 IP、用户名、主机名、私钥或日志。个性化规则文件和拉回的 `.csv`/`.etl`/`.bak`/`.reg` 等文件均已加入 `.gitignore`。

---

## 快速开始（3 步）

### 第 1 步：在目标 Windows 主机开启 OpenSSH Server

在目标机打开**管理员 PowerShell**，执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\enable-openssh-server.ps1
```

该脚本会自动安装 `OpenSSH.Server`、启动并设 `sshd` 为开机自启、放行防火墙 TCP `22` 端口，并将默认 Shell 设为 Windows PowerShell 5.1。

### 第 2 步：在本机配置管理员免密 SSH 与调优工作区

在**本机工作站**运行（把 `192.168.1.50` 和 `winadmin` 换成你的目标 IP 和用户名）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-remote-win.ps1 `
    -TargetHost 192.168.1.50 `
    -TargetUser winadmin `
    -Alias win-target `
    -WorkspaceDir "$env:USERPROFILE\Desktop\win-tuning" `
    -Lang zh-CN
```

脚本会自动完成：
1. 生成 `ed25519` 密钥对（若 `~/.ssh/id_ed25519` 不存在）。
2. 将公钥写入 `C:\ProgramData\ssh\administrators_authorized_keys` 并设置严格的 `icacls` 权限（`Administrators:F`、`SYSTEM:F`、移除继承）。
3. 将远端 `HKLM\SOFTWARE\OpenSSH\DefaultShell` 设为 PowerShell 5.1。
4. 备份 `~/.ssh/config` 并追加 `Host win-target` 配置。
5. 自动验证免密登录、PowerShell 版本和 `High Mandatory Level`（`S-1-16-12288`）管理员提权。
6. 在 `<WorkspaceDir>\.agents\rules\remote-win.md` 生成自动生效的调优规则文件。

> **手动配置参考**：见 [`templates/ssh-config.example`](templates/ssh-config.example) 和 [`templates/.agents/rules/remote-win.zh-CN.md.example`](templates/.agents/rules/remote-win.zh-CN.md.example)。

### 第 3 步：在 Antigravity IDE 打开本地工作区文件夹

**不需要再点 Remote SSH**。直接用 Antigravity IDE 打开本机工作区文件夹（例如桌面的 `win-tuning`），直接提需求即可——Agent 会自动加载 `.agents/rules/remote-win.md`，在后台通过 `ssh win-target` 操作目标机。

*（可选）* 如果还需要频繁用编辑器改远端源码，可以把共享目录挂载成本机 `Z:` 盘（**仅用于改代码**，编译压测仍走 SSH 在远端本地盘运行）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\mount-smb-share.ps1 `
    -TargetHost 192.168.1.50 `
    -ShareName project `
    -TargetUser winadmin
```

---

## CPU 与软件调优闭环示例

在 Antigravity IDE 聊天框里可以直接这么问：

> “先帮我摸底一下远端 Windows 的 CPU 拓扑、当前 `powercfg` 电源计划、高占用进程，以及 `<目标软件名>` 的配置文件路径。先总结存到本工作区，再给调优建议。”

Agent 可通过 SSH 在远端直接调用的常见 CLI 采样命令：

```powershell
# Intel VTune CLI 热点采样并导出 CSV
vtune -collect hotspots -result-dir C:\bench\r01 -- C:\bench\app.exe
vtune -report hotspots -result-dir C:\bench\r01 -format csv -report-output C:\bench\r01.csv

# AMD uProf CLI
AMDuProfCLI collect --config tbp -o C:\bench\uprof_r01 C:\bench\app.exe
AMDuProfCLI report -i C:\bench\uprof_r01

# Windows 自带 WPR/ETW（生成的 .etl 拉回本机 WPA 查看，零干扰被测 CPU）
wpr -start CPU -filemode
# ... 运行压测 ...
wpr -stop C:\bench\cpu_trace.etl

# 查询当前电源计划与 CPU 信息
powercfg /getactivescheme
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed
```

---

## Windows OpenSSH 常见避坑表

| 现象 | 原因 | 解决方法 |
| --- | --- | --- |
| 写了 `~/.ssh/authorized_keys` 还是要输密码 | 管理员组账号默认不读用户目录下的 `authorized_keys` | 公钥必须写入 `C:\ProgramData\ssh\administrators_authorized_keys` |
| 写入了管理员公钥文件还是提示密码 | 文件 NTFS 权限过宽 | 执行 `icacls C:\ProgramData\ssh\administrators_authorized_keys /inheritance:r /grant Administrators:F /grant SYSTEM:F` |
| 中文输出乱码（``） | 远端控制台默认 GBK 编码 | 命令前加 `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;` |
| `&&` 或 `||` 报错 | 远端默认 Shell 为 Windows PowerShell 5.1 | 改用 `;` 并检查 `$LASTEXITCODE` 或 `$?` |
| 压测速度异常慢 | 在 SMB 共享盘（`Z:\`）上直接编译/压测 | 共享盘只改代码，编译和压测必须在远端本地 SSD 路径通过 SSH 执行 |

---

## 目录结构

```text
├── README.md
├── README.zh-CN.md
├── LICENSE
├── .gitignore
├── docs/
│   ├── architecture-en.svg           # 双平面架构链路图（英文版）
│   └── architecture-zh.svg           # 双平面架构链路图（中文版）
├── scripts/
│   ├── enable-openssh-server.ps1     # 目标机：开启 sshd、放行 22 端口、设默认 PowerShell 5.1
│   ├── setup-remote-win.ps1          # 本机：免密密钥、管理员 ACL、SSH config、初始化工作区
│   └── mount-smb-share.ps1           # 可选：挂载/卸载 SMB 共享盘（仅用于改源码）
└── templates/
    ├── ssh-config.example            # 脱敏 ~/.ssh/config 模板
    └── .agents/rules/
        ├── remote-win.md.example         # 工作区 Agent 规则模板（英文版）
        └── remote-win.zh-CN.md.example   # 工作区 Agent 规则模板（中文版）
```

---

## 开源协议

基于 [MIT License](LICENSE) 开源。

Copyright © 2026 shw. All rights reserved.
