#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- Color helpers ---
function Write-Success { param([string]$Msg) Write-Host ('[+] ' + $Msg) -ForegroundColor Green }
function Write-Info    { param([string]$Msg) Write-Host ('[*] ' + $Msg) -ForegroundColor Cyan }
function Write-Step    { param([string]$Msg) Write-Host ('`n=== ' + $Msg + ' ===') -ForegroundColor Yellow }
function Write-Err     { param([string]$Msg) Write-Host ('[!] ' + $Msg) -ForegroundColor Red }

# --- Interactive prompts ---
Write-Host ''
Write-Host '##############################' -ForegroundColor Magenta
Write-Host '  Server Provisioning Tool'     -ForegroundColor Magenta
Write-Host '##############################' -ForegroundColor Magenta
Write-Host ''

$TargetIP    = Read-Host 'Ziel-IP-Adresse'
$InitUser    = Read-Host 'Initialer Benutzer [root]'
if ([string]::IsNullOrWhiteSpace($InitUser)) { $InitUser = 'root' }
$NewHostname = Read-Host 'Neuer Hostname'
$RandomPort  = Get-Random -Minimum 10000 -Maximum 65535
$NewSSHPort  = Read-Host ('Neuer SSH-Port [' + $RandomPort + ']')
if ([string]::IsNullOrWhiteSpace($NewSSHPort)) { $NewSSHPort = [string]$RandomPort }
$NewAdmin    = Read-Host 'Neuer Admin-Benutzer [admin]'
if ([string]::IsNullOrWhiteSpace($NewAdmin)) { $NewAdmin = 'admin' }

# Validate inputs
if ([string]::IsNullOrWhiteSpace($TargetIP))   { Write-Err 'IP-Adresse darf nicht leer sein.'; exit 1 }
if ([string]::IsNullOrWhiteSpace($NewHostname)) { Write-Err 'Hostname darf nicht leer sein.';   exit 1 }
if ($NewSSHPort -notmatch '^\d+$' -or [int]$NewSSHPort -lt 1 -or [int]$NewSSHPort -gt 65535) {
    Write-Err ('Ungueltiger Port: ' + $NewSSHPort); exit 1
}

Write-Host ''
Write-Info 'Zusammenfassung:'
Write-Info ('  Ziel:        ' + $InitUser + '@' + $TargetIP)
Write-Info ('  Hostname:    ' + $NewHostname)
Write-Info ('  SSH-Port:    ' + $NewSSHPort)
Write-Info ('  Admin-User:  ' + $NewAdmin)
Write-Host ''

# --- SSH Key Generation ---
Write-Step 'SSH-Key Generierung'

$KeyName = 'id_ed25519_' + $NewHostname
$KeyDir  = Join-Path $env:USERPROFILE '.ssh'
$KeyPath = Join-Path $KeyDir $KeyName
$KeyPathUnix = $KeyPath -replace '\\','/'

if (-not (Test-Path $KeyDir)) {
    New-Item -ItemType Directory -Path $KeyDir -Force | Out-Null
}

if (Test-Path $KeyPath) {
    Write-Info ('Key existiert bereits: ' + $KeyPath)
} else {
    Write-Info ('Generiere Ed25519-Key: ' + $KeyPath)
    $genArgs = @('-t', 'ed25519', '-f', $KeyPathUnix, '-N', '""', '-C', ($NewAdmin + '@' + $NewHostname))
    $proc = Start-Process -FilePath 'ssh-keygen' -ArgumentList $genArgs -NoNewWindow -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        Write-Err ('ssh-keygen fehlgeschlagen - Exit Code ' + $proc.ExitCode)
        exit 1
    }
    Write-Success 'Key erfolgreich generiert.'
}

$PubKeyPath = $KeyPath + '.pub'
if (-not (Test-Path $PubKeyPath)) { Write-Err ('Public Key nicht gefunden: ' + $PubKeyPath); exit 1 }
$PubKeyContent = (Get-Content $PubKeyPath -Raw).Trim()
Write-Success ('Public Key geladen - ' + $PubKeyContent.Length + ' Zeichen.')

# Common SSH options
$SSHOpts = @('-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=15')

# --- Upload public key ---
Write-Step 'Public Key auf Server kopieren'
Write-Info ('Passwort fuer ' + $InitUser + '@' + $TargetIP + ' wird jetzt abgefragt...')

$scpTarget = $InitUser + '@' + $TargetIP + ':/tmp/authorized_key_new'
$scpPubArgs = $SSHOpts + @($PubKeyPath, $scpTarget)
Write-Info ('scp ' + ($scpPubArgs -join ' '))
& scp @scpPubArgs
if ($LASTEXITCODE -ne 0) { Write-Err 'SCP Upload des Public Keys fehlgeschlagen.'; exit 1 }
Write-Success 'Public Key hochgeladen nach /tmp/authorized_key_new'

# --- Upload hardening script ---
Write-Step 'Hardening-Skript hochladen'

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Definition
$HardenScript = Join-Path $ScriptDir 'harden.sh'
if (-not (Test-Path $HardenScript)) { Write-Err ('harden.sh nicht gefunden in ' + $ScriptDir); exit 1 }

$scpScriptTarget = $InitUser + '@' + $TargetIP + ':/tmp/harden.sh'
$scpScriptArgs = $SSHOpts + @($HardenScript, $scpScriptTarget)
Write-Info ('scp ' + ($scpScriptArgs -join ' '))
& scp @scpScriptArgs
if ($LASTEXITCODE -ne 0) { Write-Err 'SCP Upload des Hardening-Skripts fehlgeschlagen.'; exit 1 }
Write-Success 'harden.sh hochgeladen nach /tmp/harden.sh'

# --- Execute hardening script remotely ---
Write-Step 'Hardening-Skript remote ausfuehren'
Write-Info ('Starte Hardening auf ' + $TargetIP + ' -- Hostname=' + $NewHostname + ' Port=' + $NewSSHPort + ' Admin=' + $NewAdmin)
Write-Info 'Das Passwort wird erneut abgefragt...'

$remoteCmd = 'chmod +x /tmp/harden.sh; /tmp/harden.sh ' + "'" + $NewHostname + "' '" + $NewSSHPort + "' '" + $NewAdmin + "'"
$sshTarget = $InitUser + '@' + $TargetIP
$sshRunArgs = $SSHOpts + @($sshTarget, $remoteCmd)
Write-Info ('ssh ' + ($sshRunArgs -join ' '))
& ssh @sshRunArgs
if ($LASTEXITCODE -ne 0) {
    Write-Err ('Remote-Ausfuehrung fehlgeschlagen - Exit Code ' + $LASTEXITCODE)
    exit 1
}
Write-Success 'Hardening-Skript erfolgreich ausgefuehrt.'

# --- Update local SSH config ---
Write-Step 'Lokale SSH-Konfiguration aktualisieren'

$SSHConfigPath = Join-Path $KeyDir 'config'
$ProvDate = Get-Date -Format 'yyyy-MM-dd'

$HostBlock = @(
    '',
    ('# --- ' + $NewHostname + ' - provisioniert ' + $ProvDate + ' ---'),
    ('Host ' + $NewHostname),
    ('    HostName ' + $TargetIP),
    ('    User ' + $NewAdmin),
    ('    Port ' + $NewSSHPort),
    ('    IdentityFile ' + $KeyPathUnix),
    '    IdentitiesOnly yes'
) -join "`n"

if (Test-Path $SSHConfigPath) {
    $existingConfig = Get-Content $SSHConfigPath -Raw
    $pattern = 'Host\s+' + [regex]::Escape($NewHostname) + '\b'
    if ($existingConfig -match $pattern) {
        Write-Info ('Eintrag fuer ' + $NewHostname + ' existiert bereits in SSH-Config.')
    } else {
        Add-Content -Path $SSHConfigPath -Value $HostBlock
        Write-Success 'SSH-Config-Eintrag hinzugefuegt.'
    }
} else {
    Set-Content -Path $SSHConfigPath -Value $HostBlock.TrimStart()
    Write-Success ('SSH-Config erstellt mit Eintrag fuer ' + $NewHostname + '.')
}

# --- Connection test ---
Write-Step 'Verbindungstest mit neuem Key und Port'
Write-Info ('Teste: ssh -i ' + $KeyPath + ' -p ' + $NewSSHPort + ' ' + $NewAdmin + '@' + $TargetIP)

Start-Sleep -Seconds 3  # Give sshd time to restart

$testArgs = @(
    '-i', $KeyPathUnix,
    '-p', $NewSSHPort,
    '-o', 'StrictHostKeyChecking=accept-new',
    '-o', 'ConnectTimeout=10',
    '-o', 'BatchMode=yes',
    ($NewAdmin + '@' + $TargetIP),
    'echo CONNECTION_OK'
)

$testResult = & ssh @testArgs 2>&1
if ($LASTEXITCODE -eq 0 -and ($testResult -match 'CONNECTION_OK')) {
    Write-Success 'Verbindung erfolgreich! Server ist bereit.'
    Write-Host ''
    Write-Success ('Verbindung ab jetzt mit:  ssh ' + $NewHostname)
    Write-Host ''
} else {
    Write-Err 'Verbindungstest fehlgeschlagen.'
    Write-Err ('Output: ' + $testResult)
    Write-Err ('Pruefe manuell: ssh -i ' + $KeyPath + ' -p ' + $NewSSHPort + ' ' + $NewAdmin + '@' + $TargetIP)
    exit 1
}

Write-Host '##############################' -ForegroundColor Magenta
Write-Host '  Provisioning abgeschlossen'  -ForegroundColor Magenta
Write-Host '##############################' -ForegroundColor Magenta
Write-Host ''
