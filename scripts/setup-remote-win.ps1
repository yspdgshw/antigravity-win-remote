<#
.SYNOPSIS
    Configures passwordless ed25519 SSH from your local workstation to a remote
    Windows target, switches the remote default shell to PowerShell 5.1, verifies
    elevated admin access, and optionally initializes an Antigravity workspace.

.DESCRIPTION
    Run this script on your LOCAL workstation (with proxy / Internet access).
    It handles Windows OpenSSH's administrators_authorized_keys ACL requirement
    automatically so elevated admin SSH works without password prompts.

.PARAMETER TargetHost
    IP address or hostname of the target Windows machine (e.g. 192.168.1.50).

.PARAMETER TargetUser
    Windows login username on the target machine (e.g. winadmin).

.PARAMETER Alias
    SSH Host alias to add to ~/.ssh/config (default: win-target).

.PARAMETER KeyPath
    Path to the local ed25519 private key (default: ~/.ssh/id_ed25519).

.PARAMETER WorkspaceDir
    Optional local directory path to initialize as an Antigravity tuning workspace
    with .agents\rules\remote-win.md generated from the template.

.PARAMETER StandardUser
    Set this switch if TargetUser is NOT in the local Administrators group.
    Writes the key to C:\Users\<TargetUser>\.ssh\authorized_keys instead of
    C:\ProgramData\ssh\administrators_authorized_keys.

.PARAMETER SkipPowerShellDefault
    Skip setting the remote OpenSSH DefaultShell to Windows PowerShell 5.1.

.PARAMETER Lang
    Language for the generated .agents\rules\remote-win.md template ('en' or 'zh-CN').

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\setup-remote-win.ps1 `
        -TargetHost 192.168.1.50 `
        -TargetUser winadmin `
        -WorkspaceDir "$env:USERPROFILE\Desktop\win-tuning" `
        -Lang zh-CN
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$TargetHost,

    [Parameter(Mandatory = $true)]
    [string]$TargetUser,

    [string]$Alias = 'win-target',
    [string]$KeyPath = (Join-Path $env:USERPROFILE '.ssh\id_ed25519'),
    [string]$WorkspaceDir = '',
    [switch]$StandardUser,
    [switch]$SkipPowerShellDefault,
    [ValidateSet('en', 'zh-CN')]
    [string]$Lang = 'en'
)

$ErrorActionPreference = 'Stop'

$sshDir = Split-Path -Parent $KeyPath
if (-not (Test-Path $sshDir)) {
    New-Item -ItemType Directory -Path $sshDir -Force | Out-Null
}

# Step 1: Ensure local ed25519 keypair exists
if (-not (Test-Path $KeyPath)) {
    Write-Host "[1/6] Generating ed25519 SSH key at $KeyPath..." -ForegroundColor Cyan
    ssh-keygen -t ed25519 -N '""' -f $KeyPath
    if ($LASTEXITCODE -ne 0) {
        throw "ssh-keygen failed with exit code $LASTEXITCODE"
    }
} else {
    Write-Host "[1/6] Using existing SSH key: $KeyPath" -ForegroundColor Cyan
}

$pubKeyPath = "$KeyPath.pub"
if (-not (Test-Path $pubKeyPath)) {
    throw "Public key not found: $pubKeyPath"
}
$pubKeyContent = (Get-Content -Raw -Encoding UTF8 $pubKeyPath).Trim()

# Step 2: Upload and install public key on target Windows host
$remote = "$TargetUser@$TargetHost"
Write-Host "[2/6] Uploading public key to $remote (enter target password when prompted)..." -ForegroundColor Cyan

if ($StandardUser) {
    $tempRemote = 'C:/Windows/Temp/agy_temp_key.pub'
    $scpTarget = "${remote}:$tempRemote"
    scp $pubKeyPath $scpTarget
    if ($LASTEXITCODE -ne 0) { throw "scp failed with exit code $LASTEXITCODE" }

    Write-Host 'Installing key into user authorized_keys...'
    $installCmd = "powershell -NoProfile -Command `"`$sshDir = Join-Path `$env:USERPROFILE '.ssh'; if (!(Test-Path `$sshDir)) { New-Item -ItemType Directory -Path `$sshDir -Force | Out-Null }; `$auth = Join-Path `$sshDir 'authorized_keys'; Add-Content -Path `$auth -Value (Get-Content -Raw '$tempRemote').Trim() -Encoding Ascii; Remove-Item '$tempRemote' -Force`""
    ssh $remote $installCmd
    if ($LASTEXITCODE -ne 0) { throw "Failed to install standard user authorized_keys." }
} else {
    $tempRemote = 'C:/ProgramData/ssh/agy_temp_key.pub'
    $scpTarget = "${remote}:$tempRemote"
    scp $pubKeyPath $scpTarget
    if ($LASTEXITCODE -ne 0) { throw "scp failed with exit code $LASTEXITCODE" }

    Write-Host 'Installing key into administrators_authorized_keys with strict ACL...'
    # Use individual PowerShell invocations via -Command so it works whether
    # the remote default shell is currently cmd.exe or PowerShell.
    $installCmd = "powershell -NoProfile -Command `"`$auth = 'C:\ProgramData\ssh\administrators_authorized_keys'; `$key = (Get-Content -Raw '$tempRemote').Trim(); if (Test-Path `$auth) { `$existing = Get-Content -Raw `$auth } else { `$existing = '' }; if (`$existing -notlike ('*' + `$key + '*')) { Add-Content -Path `$auth -Value `$key -Encoding Ascii }; Remove-Item '$tempRemote' -Force; icacls `$auth /inheritance:r /grant Administrators:F /grant SYSTEM:F`""
    ssh $remote $installCmd
    if ($LASTEXITCODE -ne 0) { throw "Failed to install administrators_authorized_keys." }
}

# Step 3: Optionally set remote DefaultShell to PowerShell 5.1
if (-not $SkipPowerShellDefault) {
    Write-Host '[3/6] Setting remote OpenSSH DefaultShell to Windows PowerShell 5.1...' -ForegroundColor Cyan
    ssh -i $KeyPath -o IdentitiesOnly=yes -o BatchMode=yes $remote 'reg add HKLM\SOFTWARE\OpenSSH /v DefaultShell /t REG_SZ /d C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe /f'
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'Could not set DefaultShell automatically (may require Administrator rights).'
    }
} else {
    Write-Host '[3/6] Skipping remote DefaultShell update.' -ForegroundColor Yellow
}

# Step 4: Update local ~/.ssh/config (with backup)
Write-Host "[4/6] Updating local ~/.ssh/config with alias '$Alias'..." -ForegroundColor Cyan
$configPath = Join-Path $env:USERPROFILE '.ssh\config'
$identityForConfig = ($KeyPath -replace '\\', '/')
$existingConfig = if (Test-Path $configPath) { Get-Content -Raw -Encoding UTF8 $configPath } else { '' }

if ($existingConfig -match "(?m)^Host\s+$([regex]::Escape($Alias))\s*$") {
    Write-Host "Alias '$Alias' already exists in $configPath; leaving it unchanged." -ForegroundColor Yellow
} else {
    if (Test-Path $configPath) {
        $backupPath = "$configPath.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Copy-Item -Path $configPath -Destination $backupPath -Force
        Write-Host "Backed up existing SSH config to $backupPath"
    }
    $entry = @"

# Remote Windows tuning target (antigravity-win-remote)
Host $Alias
    HostName $TargetHost
    User $TargetUser
    IdentityFile $identityForConfig
    IdentitiesOnly yes
    ServerAliveInterval 30
    ServerAliveCountMax 5
"@
    Add-Content -Path $configPath -Value $entry -Encoding UTF8
    Write-Host "Added 'Host $Alias' to $configPath"
}

# Step 5: Verify passwordless SSH + shell + elevation
Write-Host "[5/6] Verifying passwordless SSH via 'ssh $Alias'..." -ForegroundColor Cyan
$verifyScript = '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; Write-Output ("HOST=" + (hostname)); Write-Output ("USER=" + (whoami)); Write-Output ("PS=" + $PSVersionTable.PSVersion.ToString()); $elev = (whoami /groups | Select-String S-1-16-12288); if ($elev) { Write-Output "ELEVATED=True" } else { Write-Output "ELEVATED=False" }'
$verifyOut = ssh -o BatchMode=yes -o ConnectTimeout=8 $Alias $verifyScript
if ($LASTEXITCODE -ne 0) {
    throw "Passwordless verification failed with exit code $LASTEXITCODE"
}
$verifyOut | ForEach-Object { Write-Host "  $_" }

# Step 6: Optionally initialize local Antigravity workspace with rules
if ($WorkspaceDir) {
    Write-Host "[6/6] Initializing Antigravity workspace at $WorkspaceDir..." -ForegroundColor Cyan
    $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
    $repoRoot = Split-Path -Parent $scriptRoot
    $templateName = if ($Lang -eq 'zh-CN') { 'remote-win.zh-CN.md.example' } else { 'remote-win.md.example' }
    $templatePath = Join-Path $repoRoot "templates\.agents\rules\$templateName"
    if (-not (Test-Path $templatePath)) {
        throw "Rule template not found: $templatePath"
    }

    $rulesDir = Join-Path $WorkspaceDir '.agents\rules'
    New-Item -ItemType Directory -Path $rulesDir -Force | Out-Null
    $destRule = Join-Path $rulesDir 'remote-win.md'

    $ruleContent = Get-Content -Raw -Encoding UTF8 $templatePath
    $ruleContent = $ruleContent.Replace('{{ALIAS}}', $Alias).Replace('{{TARGET_HOST}}', $TargetHost).Replace('{{TARGET_USER}}', $TargetUser)
    Set-Content -Path $destRule -Value $ruleContent -Encoding UTF8
    Write-Host "Created workspace rule: $destRule"
} else {
    Write-Host '[6/6] No -WorkspaceDir provided; skipped workspace initialization.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host 'Setup complete! Open your local workspace folder in Antigravity IDE (no Remote SSH needed).' -ForegroundColor Green
