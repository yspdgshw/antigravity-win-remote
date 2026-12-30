<#
.SYNOPSIS
    Enables Windows OpenSSH Server on the target Windows host and optionally
    switches the default SSH shell to Windows PowerShell 5.1.

.DESCRIPTION
    Run this script in an elevated (Administrator) PowerShell window on the
    target Windows machine that will be tuned remotely via Antigravity IDE.

.PARAMETER Port
    TCP port for sshd firewall allow rule (default: 22).

.PARAMETER SkipPowerShellDefault
    Skip setting HKLM:\SOFTWARE\OpenSSH\DefaultShell to Windows PowerShell 5.1.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\enable-openssh-server.ps1
#>

[CmdletBinding()]
param(
    [int]$Port = 22,
    [switch]$SkipPowerShellDefault
)

$ErrorActionPreference = 'Stop'

# Ensure running as Administrator
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Please run this script in an elevated (Administrator) PowerShell window.'
}

Write-Host '[1/4] Checking OpenSSH Server capability...' -ForegroundColor Cyan
$cap = Get-WindowsCapability -Online | Where-Object { $_.Name -like 'OpenSSH.Server*' } | Select-Object -First 1
if (-not $cap) {
    throw 'OpenSSH.Server capability was not found on this Windows build.'
}
if ($cap.State -ne 'Installed') {
    Write-Host "Installing $($cap.Name)..."
    Add-WindowsCapability -Online -Name $cap.Name | Out-Null
} else {
    Write-Host "$($cap.Name) is already installed."
}

Write-Host '[2/4] Configuring and starting sshd service...' -ForegroundColor Cyan
Set-Service -Name sshd -StartupType Automatic
if ((Get-Service -Name sshd).Status -ne 'Running') {
    Start-Service -Name sshd
}
Write-Host "sshd status: $((Get-Service -Name sshd).Status)"

Write-Host "[3/4] Ensuring Windows Firewall rule for TCP port $Port..." -ForegroundColor Cyan
$ruleName = "OpenSSH-Server-In-TCP-$Port"
if ($Port -eq 22) {
    $existingRule = Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue
} else {
    $existingRule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
}

if (-not $existingRule) {
    New-NetFirewallRule -Name $ruleName `
        -DisplayName "OpenSSH Server (sshd) TCP $Port" `
        -Enabled True `
        -Direction Inbound `
        -Protocol TCP `
        -Action Allow `
        -LocalPort $Port | Out-Null
    Write-Host "Created firewall rule: $ruleName"
} else {
    if ($existingRule.Enabled -ne 'True') {
        Enable-NetFirewallRule -Name $existingRule.Name | Out-Null
    }
    Write-Host "Firewall rule already exists: $($existingRule.Name)"
}

if (-not $SkipPowerShellDefault) {
    Write-Host '[4/4] Setting default SSH shell to Windows PowerShell 5.1...' -ForegroundColor Cyan
    $regPath = 'HKLM:\SOFTWARE\OpenSSH'
    if (-not (Test-Path $regPath)) {
        New-Item -Path $regPath -Force | Out-Null
    }
    $psPath = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
    New-ItemProperty -Path $regPath -Name 'DefaultShell' -Value $psPath -PropertyType String -Force | Out-Null
    Write-Host "DefaultShell set to: $psPath"
} else {
    Write-Host '[4/4] Skipping DefaultShell change.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host 'Done! Next, run scripts\setup-remote-win.ps1 from your local workstation.' -ForegroundColor Green
