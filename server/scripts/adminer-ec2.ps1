# Opens Adminer on the EC2 through an SSH tunnel.
# Adminer is only reachable from the server itself; this forwards
# http://localhost:8081 -> EC2 localhost:80 while this window is open.
$ErrorActionPreference = "Stop"
$Host.UI.RawUI.WindowTitle = "Adminer (EC2) - cerra esta ventana para desconectar"

$ServerHost = "ubuntu@54.21.18.16"
$LocalPort  = 8081
$RepoKey    = Join-Path $PSScriptRoot "..\wz.pem"
$Key        = Join-Path $env:USERPROFILE ".ssh\wz-ec2.pem"

# ssh refuses keys other users can read (OneDrive copies inherit broad ACLs),
# so keep a private copy in ~/.ssh.
if (-not (Test-Path $Key)) {
    if (-not (Test-Path $RepoKey)) { Write-Host "No encuentro la llave: $RepoKey" -ForegroundColor Red; Read-Host "Enter para salir"; exit 1 }
    New-Item -ItemType Directory -Force (Split-Path $Key) | Out-Null
    Copy-Item $RepoKey $Key
    icacls $Key /inheritance:r /grant:r "$($env:USERNAME):(R)" | Out-Null
}

$busy = Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue
if ($busy) {
    Write-Host "El puerto $LocalPort ya esta en uso (quizas ya hay un tunel abierto). Abriendo el navegador..."
    Start-Process "http://localhost:$LocalPort/adminer.php"
    Start-Sleep 3
    exit 0
}

Write-Host "Conectando con la EC2..."
$ssh = Start-Process ssh -ArgumentList @("-i", "`"$Key`"", "-N", "-o", "ExitOnForwardFailure=yes",
        "-o", "ServerAliveInterval=30", "-o", "StrictHostKeyChecking=accept-new",
        "-L", "$($LocalPort):localhost:80", $ServerHost) -NoNewWindow -PassThru

for ($i = 0; $i -lt 40; $i++) {
    if ($ssh.HasExited) { break }
    if (Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue) { break }
    Start-Sleep -Milliseconds 250
}
if ($ssh.HasExited) {
    Write-Host "No se pudo abrir el tunel (la EC2 esta prendida?)." -ForegroundColor Red
    Read-Host "Enter para salir"
    exit 1
}

Start-Process "http://localhost:$LocalPort/adminer.php"
Write-Host ""
Write-Host "Adminer abierto en http://localhost:$LocalPort/adminer.php" -ForegroundColor Green
Write-Host "Servidor: localhost  |  Base: wz_db"
Write-Host "Cerra esta ventana (o Ctrl+C) para desconectar."
Wait-Process -Id $ssh.Id
