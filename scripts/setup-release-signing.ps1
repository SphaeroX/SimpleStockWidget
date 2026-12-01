# Erzeugt einmalig einen festen Release-Schlüssel und hinterlegt ihn als GitHub-Secrets.
# Danach signiert jeder CI-Build mit demselben Schlüssel, und neue APKs lassen sich
# über die installierte App drüberinstallieren (Einstellungen bleiben erhalten).
#
# Voraussetzungen: keytool (JDK) und gh (angemeldet, Schreibrechte aufs Repo).
# Aufruf aus dem Repo-Root:  powershell -ExecutionPolicy Bypass -File scripts\setup-release-signing.ps1
#
# Der Schlüssel landet AUSSERHALB des Repos unter %USERPROFILE%\.simplestockwidget\.
# Sichere diesen Ordner (z. B. Passwort-Manager)! Geht der Schlüssel verloren,
# muss die App einmal deinstalliert werden.

$ErrorActionPreference = 'Stop'

$alias = 'simplestock'
$dir = Join-Path $env:USERPROFILE '.simplestockwidget'
$keystore = Join-Path $dir 'release.jks'
$passwordFile = Join-Path $dir 'release-password.txt'

$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool -and $env:JAVA_HOME) { $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
if (-not $keytool -or -not (Test-Path $keytool)) { throw 'keytool nicht gefunden (JDK installieren oder JAVA_HOME setzen).' }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI (gh) nicht gefunden.' }

New-Item -ItemType Directory -Force $dir | Out-Null

if (Test-Path $keystore) {
    Write-Host "Vorhandener Schlüssel wird wiederverwendet: $keystore"
    if (-not (Test-Path $passwordFile)) { throw "Passwortdatei fehlt: $passwordFile" }
    $password = (Get-Content $passwordFile -Raw).Trim()
} else {
    # Zufälliges Passwort ohne Sonderzeichen (vermeidet Quoting-Probleme).
    $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $password = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
    Set-Content -Path $passwordFile -Value $password -Encoding ascii -NoNewline

    & $keytool -genkeypair -v -keystore $keystore -storetype PKCS12 `
        -alias $alias -keyalg RSA -keysize 4096 -validity 36500 `
        -storepass $password -keypass $password `
        -dname 'CN=SimpleStockWidget, O=Private, C=DE' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'keytool ist fehlgeschlagen.' }
    Write-Host "Neuer Schlüssel erzeugt: $keystore"
}

$base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore))

# --body statt stdin: PowerShell hängt beim Pipen an native Programme einen Zeilenumbruch an.
function Set-RepoSecret([string]$name, [string]$value) {
    gh secret set $name --body $value
    if ($LASTEXITCODE -ne 0) { throw "gh secret set $name ist fehlgeschlagen." }
}
Set-RepoSecret 'SSW_KEYSTORE_BASE64' $base64
Set-RepoSecret 'SSW_KEYSTORE_PASSWORD' $password
Set-RepoSecret 'SSW_KEY_ALIAS' $alias
Set-RepoSecret 'SSW_KEY_PASSWORD' $password

Write-Host ''
Write-Host 'Fertig. Secrets SSW_KEYSTORE_BASE64, SSW_KEYSTORE_PASSWORD, SSW_KEY_ALIAS, SSW_KEY_PASSWORD sind gesetzt.'
Write-Host "WICHTIG: Ordner $dir sichern (Schlüssel + Passwort)."
