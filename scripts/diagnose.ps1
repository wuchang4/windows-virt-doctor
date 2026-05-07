<#
.SYNOPSIS
    Windows 虚拟化诊断脚本 — 自动检测 HNS/Hyper-V/ICS/WSL 状态
.DESCRIPTION
    执行前置检查并输出诊断报告，帮助快速定位 WSL2/Hyper-V 创建失败根因。
    结果保存到 ~/.clawdbot/diagnostics/virt-snapshot-<timestamp>.json
#>

$report = @{}
$report.Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$report.ComputerName = $env:COMPUTERNAME
$report.WindowsBuild = [System.Environment]::OSVersion.Version.ToString()
$report.InsiderBuild = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").DisplayVersion

Write-Host "╔══════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  Windows 虚拟化诊断工具 v1.0            ║" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

# ── 1. HNS 网络检查 ──
Write-Host "━━━ [1/7] HNS 网络状态 ━━━" -ForegroundColor Yellow
try {
    $hnsNetworks = Get-HNSNetwork -ErrorAction Stop
    if ($hnsNetworks) {
        foreach ($net in $hnsNetworks) {
            Write-Host "  ✅ 网络: $($net.Name)" -ForegroundColor Green
            Write-Host "     Type: $($net.Type)" -ForegroundColor Gray
            foreach ($sub in $net.Subnets) {
                Write-Host "     Subnet: $($sub.AddressPrefix)  Gateway: $($sub.GatewayAddress)" -ForegroundColor Gray
            }
        }
        $report.HNSNetworks = $hnsNetworks | Select-Object Name, Type, @{N="Subnets";E={$_.Subnets.AddressPrefix -join ", "}}
        $report.HNSHealthy = $true
    } else {
        Write-Host "  ❌ HNS 网络为空！" -ForegroundColor Red
        $report.HNSNetworks = $null
        $report.HNSHealthy = $false
    }
} catch {
    Write-Host "  ❌ Get-HNSNetwork 失败: $_" -ForegroundColor Red
    $report.HNSNetworks = $null
    $report.HNSHealthy = $false
}

# ── 2. NAT 检查 ──
Write-Host ""
Write-Host "━━━ [2/7] NAT 状态 ━━━" -ForegroundColor Yellow
$nat = Get-NetNat -ErrorAction SilentlyContinue
if ($nat) {
    Write-Host "  ✅ NAT 存在" -ForegroundColor Green
    $nat | Format-Table Name, ExternalIPInterfaceAddressPrefix, InternalIPInterfaceAddressPrefix -AutoSize
    $report.NAT = $nat | Select-Object Name, ExternalIPInterfaceAddressPrefix, InternalIPInterfaceAddressPrefix
} else {
    Write-Host "  ❌ NetNat 为空（可能影响 WSL2 联网）" -ForegroundColor Red
    $report.NAT = $null
}

# ── 3. vEthernet 网卡检查 ──
Write-Host ""
Write-Host "━━━ [3/7] 虚拟网卡状态 ━━━" -ForegroundColor Yellow
$vEth = Get-NetAdapter | Where-Object {$_.Name -like "*vEthernet*"}
if ($vEth) {
    foreach ($v in $vEth) {
        $status = if ($v.Status -eq "Up") { "✅" } else { "❌" }
        Write-Host "  $status $($v.Name)" -ForegroundColor $(if($v.Status -eq "Up"){"Green"}else{"Red"})
        Write-Host "     状态: $($v.Status) | 速度: $($v.LinkSpeed)" -ForegroundColor Gray
    }
    $report.VEthernet = $vEth | Select-Object Name, Status, LinkSpeed
} else {
    Write-Host "  ❌ 没有虚拟网卡" -ForegroundColor Red
    $report.VEthernet = $null
}

# ── 4. Hyper-V 服务检查 ──
Write-Host ""
Write-Host "━━━ [4/7] Hyper-V 服务 ━━━" -ForegroundColor Yellow
$svcs = Get-Service vmcompute, hns, vmms -ErrorAction SilentlyContinue
foreach ($svc in $svcs) {
    $icon = if ($svc.Status -eq "Running") { "✅" } else { "❌" }
    Write-Host "  $icon $($svc.Name): $($svc.Status)" -ForegroundColor $(if($svc.Status -eq "Running"){"Green"}else{"Red"})
}
$report.HVServices = $svcs | Select-Object Name, Status, StartType

# ── 5. 虚拟交换机检查 ──
Write-Host ""
Write-Host "━━━ [5/7] 虚拟交换机 ━━━" -ForegroundColor Yellow
$switches = Get-VMSwitch -ErrorAction SilentlyContinue
if ($switches) {
    foreach ($sw in $switches) {
        Write-Host "  ✅ $($sw.Name) ($($sw.SwitchType))" -ForegroundColor Green
    }
    $report.VMSwitches = $switches | Select-Object Name, SwitchType, Notes
} else {
    Write-Host "  ❌ 没有虚拟交换机" -ForegroundColor Red
    $report.VMSwitches = $null
}

# ── 6. WSL 状态检查 ──
Write-Host ""
Write-Host "━━━ [6/7] WSL 发行版 ━━━" -ForegroundColor Yellow
$wslOutput = wsl -l -v 2>&1 | Out-String
Write-Host "  $($wslOutput -replace "`n","`n  ")" -ForegroundColor Gray
$report.WSLDistros = $wslOutput

$wslVer = wsl --version 2>&1 | Out-String
$report.WSLVersion = $wslVer

# ── 7. 网卡冲突检查 ──
Write-Host ""
Write-Host "━━━ [7/7] 网卡冲突检查 ━━━" -ForegroundColor Yellow
$allAdapters = Get-NetAdapter | Where-Object {$_.Status -eq "Up"}
$ips = @()
foreach ($adapter in $allAdapters) {
    $ipConfig = Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -ErrorAction SilentlyContinue | Where-Object {$_.AddressFamily -eq "IPv4"}
    foreach ($ip in $ipConfig) {
        $ips += [PSCustomObject]@{
            Interface = $adapter.Name
            IP = $ip.IPAddress
            Prefix = $ip.PrefixLength
            Network = "$($ip.IPAddress)/$($ip.PrefixLength)"
        }
        Write-Host "  📡 $($adapter.Name): $($ip.IPAddress)/$($ip.PrefixLength)" -ForegroundColor Gray
    }
}
$report.NetworkAdapters = $ips

# ── 诊断结论 ──
Write-Host ""
Write-Host "╔══════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  诊断结论                                ║" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════════╝" -ForegroundColor Cyan

$issues = @()
if (-not $report.HNSHealthy) { $issues += "HNS 损坏" }
if (-not $nat) { $issues += "NAT 丢失" }
$badSvcs = $svcs | Where-Object {$_.Status -ne "Running"}
if ($badSvcs) { $issues += "服务异常: $($badSvcs.Name -join ', ')" }
if (-not $switches) { $issues += "虚拟交换机丢失" }

if ($issues.Count -eq 0) {
    Write-Host "  ✅ HNS/NAT/服务/交换机全部正常" -ForegroundColor Green
    Write-Host "  ℹ️  如果 WSL2 仍失败，检查是否 Insider Build bug" -ForegroundColor Yellow
    $report.Conclusion = "All healthy - check Insider Build compatibility"
} else {
    Write-Host "  ❌ 发现 $($issues.Count) 个问题:" -ForegroundColor Red
    foreach ($issue in $issues) {
        Write-Host "     - $issue" -ForegroundColor Red
    }
    $report.Conclusion = "Issues found: $($issues -join ', ')"
}

# ── 保存报告 ──
$diagDir = "$env:USERPROFILE\.clawdbot\diagnostics"
New-Item -ItemType Directory -Path $diagDir -Force | Out-Null
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$reportPath = "$diagDir\virt-snapshot-$timestamp.json"
$report | ConvertTo-Json -Depth 3 | Out-File $reportPath

Write-Host ""
Write-Host "📁 诊断报告已保存: $reportPath" -ForegroundColor Cyan
Write-Host "💡 推荐方案: 请参考 windows-virt-doctor skill" -ForegroundColor Cyan
