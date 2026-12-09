# Script para actualizar PATH con Rust en la sesion actual

Write-Host "Actualizando PATH para incluir Rust..." -ForegroundColor Yellow

$rustPath = "$env:USERPROFILE\.cargo\bin"

if (Test-Path $rustPath) {
    # Actualizar PATH de la sesion actual
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
    
    if ($env:Path -notlike "*$rustPath*") {
        $env:Path += ";$rustPath"
    }
    
    Write-Host "PATH actualizado!" -ForegroundColor Green
    Write-Host ""
    Write-Host "Verificando instalacion..." -ForegroundColor Yellow
    cargo --version
    rustc --version
    Write-Host ""
    Write-Host "Ahora puedes ejecutar: npm start" -ForegroundColor Green
} else {
    Write-Host "Error: No se encontro Rust en $rustPath" -ForegroundColor Red
    Write-Host "Por favor, reinstala Rust desde: https://rustup.rs/" -ForegroundColor Yellow
}


















