# Windows Virtualization Doctor (windows-virt-doctor)

> A structured diagnostic skill for Windows virtualization issues — WSL2, Hyper-V, Docker Desktop, HNS, and NIC conflicts.
> 
> Windows 虚拟化诊断工具 — 框架化排查 WSL2/Hyper-V/Docker 创建失败问题。

## The Problem / 问题

Windows virtualization users frequently encounter these cryptic errors:

```
Wsl/Service/CreateVm/0x80072726
Wsl/InstallDistro/Service/0x80072f78
Wsl/Service/RPC_S_CALL_FAILED
```

Root causes span from HNS (Host Network Service) corruption to ICS (Internet Connection Sharing) conflicts. Standard Microsoft guides cover isolated fixes; this skill provides a **graded diagnostic flow** from simple to deep repair.

## Features / 能力

- **5-level graded repair** (Level 0 → Level 3): Start with the simplest fix, escalate only when needed
- **Error code lookup table**: 0x80072726, RPC_S_CALL_FAILED, 0x80072f78, WSL_E_DISTRO_NOT_FOUND
- **Automated diagnostic script**: One-click health check of HNS/NAT/Hyper-V/WSL
- **Real-world battle-tested**: Every step validated during a 2-hour live debugging session on Windows 11 Insider Build 26200.8328
- **Proxy-aware**: Winget fallback for download failures behind corporate proxies

## Content / 包含

```
windows-virt-doctor/
├── SKILL.md                  # Main skill document (graded repair flow)
├── scripts/
│   └── diagnose.ps1          # One-click diagnostic script
├── README.md
└── LICENSE
```

## How to Use / 使用方法

### For WorkBuddy / Claude Code users

Copy the `SKILL.md` file to your agent's skills directory, or install from SkillHub (coming soon).

### For manual troubleshooting

Run the diagnostic script in **Administrator PowerShell**:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\diagnose.ps1
```

Then follow the SKILL.md repair flow based on the diagnosis results.

### Quick Reference

| Error Code | Meaning | Try First |
|-----------|---------|-----------|
| `0x80072726` | Address already in use | Level 2 — Reset HNS |
| `RPC_S_CALL_FAILED` | RPC communication failed | Restart vmcompute service |
| `0x80072f78` | Download failed | Use winget instead |
| `WSL_E_DISTRO_NOT_FOUND` | Distro not registered | wsl --import manually |

## Philosophy / 理念

This skill is built on a simple principle: **don't jump to the nuclear option**. Start with the least invasive fix. If it doesn't work, escalate. Every level is documented with exact PowerShell commands and expected outcomes.

## License

MIT
