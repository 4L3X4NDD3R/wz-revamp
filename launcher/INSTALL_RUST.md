# Instalación de Rust con Problemas de Conexión

## Opción 1: Descargar Instalador Manualmente

1. Visita: https://static.rust-lang.org/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe
2. Descarga el archivo `rustup-init.exe`
3. Ejecuta el instalador
4. Acepta las opciones por defecto (presiona Enter)

## Opción 2: Usar Mirror Alternativo (China)

Ya configuré las variables de entorno para usar el mirror de Tsinghua. Ahora ejecuta:

```powershell
# Descargar rustup-init con el mirror configurado
Invoke-WebRequest -Uri "https://mirrors.tuna.tsinghua.edu.cn/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe" -OutFile "rustup-init.exe"
.\rustup-init.exe
```

## Opción 3: Usar Proxy/VPN

Si tienes un proxy o VPN:

```powershell
$env:HTTP_PROXY="http://tu-proxy:puerto"
$env:HTTPS_PROXY="http://tu-proxy:puerto"
# Luego ejecuta el instalador normal
```

## Opción 4: Instalar Rust Nightly (Requerido para Tauri)

Después de instalar Rust, necesitas instalar la versión nightly:

```powershell
rustup toolchain install nightly
rustup default nightly
```

## Verificación

Después de instalar, verifica con:

```powershell
rustc --version
cargo --version
rustup --version
```

## Nota Importante

Tauri requiere:
- Rust (nightly version)
- Microsoft Visual C++ Build Tools o Visual Studio con C++

Si no tienes las herramientas de C++, descárgalas de:
https://visualstudio.microsoft.com/visual-cpp-build-tools/


















