<#
.SYNOPSIS
    Optional helper to mount or unmount a remote Windows SMB source share to a
    local drive letter (default: Z:) for fast source-code editing in Antigravity IDE.

.DESCRIPTION
    REMINDER: Use the mapped SMB drive ONLY for editing source code files.
    Always run builds, benchmarks, and CPU profiling natively on the target's
    local disk path over SSH to avoid SMB latency and cache distortion.

.PARAMETER TargetHost
    Target Windows IP address or hostname (e.g. 192.168.1.50).

.PARAMETER ShareName
    SMB share name on the target Windows machine (e.g. project).

.PARAMETER TargetUser
    Windows username for SMB authentication.

.PARAMETER DriveLetter
    Local drive letter to map (default: Z:).

.PARAMETER Persistent
    Keep the mapping across reboots (/persistent:yes).

.PARAMETER Unmount
    Remove the mapped drive letter instead of mounting it.

.EXAMPLE
    .\scripts\mount-smb-share.ps1 -TargetHost 192.168.1.50 -ShareName project -TargetUser winadmin

.EXAMPLE
    .\scripts\mount-smb-share.ps1 -DriveLetter Z: -Unmount
#>

[CmdletBinding()]
param(
    [string]$TargetHost = '',
    [string]$ShareName = '',
    [string]$TargetUser = '',
    [string]$DriveLetter = 'Z:',
    [switch]$Persistent,
    [switch]$Unmount
)

$ErrorActionPreference = 'Stop'

if ($DriveLetter -notmatch '^[A-Za-z]:$') {
    throw "DriveLetter must be in the format 'Z:' (got '$DriveLetter')."
}

if ($Unmount) {
    Write-Host "Unmounting $DriveLetter ..." -ForegroundColor Cyan
    net use $DriveLetter /delete /yes
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to unmount $DriveLetter (exit code $LASTEXITCODE)."
    }
    Write-Host "Unmounted $DriveLetter." -ForegroundColor Green
    return
}

if (-not $TargetHost -or -not $ShareName -or -not $TargetUser) {
    throw 'TargetHost, ShareName, and TargetUser are required when mounting.'
}

$uncPath = "\\$TargetHost\$ShareName"
$persistFlag = if ($Persistent) { '/persistent:yes' } else { '/persistent:no' }

Write-Host "Mounting $uncPath to $DriveLetter as $TargetUser ..." -ForegroundColor Cyan
Write-Host 'Note: Use this drive ONLY for editing source files; run builds and benchmarks via SSH.' -ForegroundColor Yellow
net use $DriveLetter $uncPath "/user:$TargetUser" '*' $persistFlag
if ($LASTEXITCODE -ne 0) {
    throw "Failed to mount $uncPath (exit code $LASTEXITCODE)."
}
Write-Host "Mounted $uncPath -> $DriveLetter" -ForegroundColor Green
