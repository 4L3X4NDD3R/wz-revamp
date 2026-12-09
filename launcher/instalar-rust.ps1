# Script para instalar Rust con manejo de errores de conexion

Write-Host "=== Instalador de Rust para Tauri ===" -ForegroundColor Cyan
Write-Host ""

# Verificar si Rust ya esta instalado
if (Get-Command rustc -ErrorAction SilentlyContinue) {
    Write-Host "Rust ya esta instalado!" -ForegroundColor Green
    rustc --version
    Write-Host ""
    Write-Host "Verificando si necesitas Rust nightly para Tauri..." -ForegroundColor Yellow
    rustup toolchain list
    exit 0
}

Write-Host "Rust no encontrado. Iniciando instalacion..." -ForegroundColor Yellow
Write-Host ""

# Intentar descargar desde diferentes fuentes
$sources = @(
    @{
        Name = "Servidor oficial (win.rustup.rs)"
        Url = "https://win.rustup.rs/x86_64"
    },
    @{
        Name = "Servidor oficial alternativo"
        Url = "https://static.rust-lang.org/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe"
    }
)

$downloaded = $false
$installerPath = "$env:TEMP\rustup-init.exe"

foreach ($source in $sources) {
    Write-Host "Intentando descargar desde: $($source.Name)..." -ForegroundColor Yellow
    try {
        Invoke-WebRequest -Uri $source.Url -OutFile $installerPath -UseBasicParsing -TimeoutSec 30
        Write-Host "Descarga exitosa!" -ForegroundColor Green
        $downloaded = $true
        break
    }
    catch {
        Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
        continue
    }
}

if (-not $downloaded) {
    Write-Host ""
    Write-Host "No se pudo descargar automaticamente." -ForegroundColor Red
    Write-Host ""
    Write-Host "OPCIONES MANUALES:" -ForegroundColor Yellow
    Write-Host "1. Descarga manual desde: https://rustup.rs/" -ForegroundColor Cyan
    Write-Host "2. O desde: https://static.rust-lang.org/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe" -ForegroundColor Cyan
    Write-Host "3. Guarda el archivo como rustup-init.exe y ejecutalo" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Si tienes problemas de conexion:" -ForegroundColor Yellow
    Write-Host "- Usa un VPN" -ForegroundColor White
    Write-Host "- Configura un proxy HTTP/HTTPS" -ForegroundColor White
    Write-Host "- Descarga desde otra red" -ForegroundColor White
    exit 1
}

Write-Host ""
Write-Host "Instalador descargado. Ejecutando..." -ForegroundColor Green
Write-Host "Presiona Enter para aceptar las opciones por defecto" -ForegroundColor Yellow
Write-Host ""

Start-Process -FilePath $installerPath -Wait -NoNewWindow

Write-Host ""
Write-Host "Instalacion completada. Verificando..." -ForegroundColor Green

# Refrescar PATH
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")

# Verificar instalacion
Start-Sleep -Seconds 2

if (Get-Command rustc -ErrorAction SilentlyContinue) {
    Write-Host ""
    Write-Host "=== Rust instalado correctamente ===" -ForegroundColor Green
    rustc --version
    cargo --version
    Write-Host ""
    Write-Host "Instalando Rust nightly (requerido para Tauri)..." -ForegroundColor Yellow
    rustup toolchain install nightly
    rustup default nightly
    Write-Host ""
    Write-Host "=== Instalacion completa! ===" -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "Rust instalado pero no encontrado en PATH." -ForegroundColor Yellow
    Write-Host "Cierra y vuelve a abrir esta terminal, o reinicia tu computadora." -ForegroundColor Yellow
    Write-Host "Luego verifica con: rustc --version" -ForegroundColor Cyan
}


















