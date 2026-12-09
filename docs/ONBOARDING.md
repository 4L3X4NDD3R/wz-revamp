# Cómo arrancar (colaboradores nuevos)

Guía para ponerse a trabajar en OG Warzone sin depender del dueño. La referencia
completa (mapa del repo, cada sistema, trampas que ya nos pasaron) está en
[`CLAUDE.md`](../CLAUDE.md): leela entera antes de tocar algo grande. Acá va el
camino mínimo para levantar todo en tu PC.

Idioma: código, comentarios y commits en inglés.

---

## 1. Requisitos

| Qué | Para qué | Notas |
|---|---|---|
| **Windows 10/11** | Todo | El server local, `pawncc.exe` y el launcher son de Windows. |
| **Git Bash** | Scripts `.sh` | Viene con Git for Windows. Los comandos de esta guía son de Git Bash salvo que diga PowerShell. |
| **Node.js 18+** (no 20.6) | CEF, launcher, web-app | `npm install` una vez en la raíz (es un monorepo con workspaces). |
| **Rust** (rustup, toolchain `stable`) con el target **`i686-pc-windows-msvc`** | `warzone.asi` y el launcher (32 bits) | `rustup target add i686-pc-windows-msvc`. `launcher/warzone-client/rust-toolchain.toml` ya lo pide. Hace falta **Visual Studio Build Tools** con "Desarrollo para el escritorio con C++". |
| **Docker Desktop** | MySQL 5.7 + Adminer locales | |
| **Python 3** | Scripts de modelos y mapas (`server/scripts/**`) | Solo si vas a preparar skins, armas, autos o mapas. |
| **GTA San Andreas 1.0 US** | Probar en el juego | La carpeta que usa el launcher (la baja de R2 o elegís una). Tiene que tener el ASI loader (`vorbisFile.dll` + `vorbisHooked.dll`), que viene en los archivos base del launcher. |

Lo que **no** está en git y vas a pedirle al dueño solo si lo necesitás (ver sección 8):
`server/wz.pem` (SSH a la EC2), `server/gamemodes/modules/db_credentials.inc`
(MySQL de producción), `~/.tauri/warzone-launcher.key` (firma del launcher),
perfil `r2` del AWS CLI. **Para trabajar en local no hace falta ninguno.**

---

## 2. Base de datos local

`docker-compose.yml` (raíz) levanta:

- `mysql_samp`: MySQL 5.7 en `localhost:3306`, usuario `root`, contraseña `admin`, base `wz_db`.
- `adminer` en <http://localhost:8080> (servidor `mysql_samp`, mismos datos).

```bash
npm run db:up     # docker compose up -d
npm run db:down   # docker compose down (los datos quedan en el volumen mysql_data)
```

No hay migraciones: al arrancar, el gamemode crea y actualiza sus tablas
(`CREATE TABLE IF NOT EXISTS` / `ALTER` en `modules/connection.pwn` y otros). Con la
base vacía alcanza para registrarse y jugar. Si necesitás datos reales (clanes,
skins, armas custom), pedile al dueño un dump: nunca copies datos de producción
por tu cuenta.

---

## 3. Servidor local (open.mp)

**Compilar el gamemode** (desde la raíz del repo, Git Bash):

```bash
./server/qawno/pawncc.exe gm.pwn -Dserver/gamemodes '-;+' '-(+' -d3
```

Genera `server/gamemodes/gm.amx` con las credenciales de DEV (las de Docker). La
tarea de build de VS Code (`.vscode/tasks.json`) usa las mismas opciones. Las
convenciones del stack (Pawn.CMD + sscanf, pp-mysql con `await`, pp-hooks,
pp-dialogs, sin YSI) están en `.cursor/rules/wz-openmp-stack.mdc`.

**Arrancar:**

```bash
cd server && ./omp-server.exe
```

La config local es `server/config.json` (el RCON queda apagado). Revisá en
`server/log.txt` que diga `plugin.mysql ... loaded`, `Network Server started ... 7779`
y que no haya `[Error]`.

**Trampa del reinicio:** el server tarda ~5 s en cerrarse. Si lo volvés a arrancar
antes de que muera el proceso viejo, omp-cef no abre el puerto **7779** y el CEF
deja de andar sin ningún error claro. Antes de arrancar de nuevo, esperá a que no
quede ninguno:

```powershell
Get-Process omp-server -ErrorAction SilentlyContinue
```

(si no devuelve nada, ya podés arrancar).

Antes de sumar un `forward`, llamar a un callback con `hook` o usar
`PC_EmulateCommand`, leé "Trampas conocidas" en `CLAUDE.md`: hay varias que rompen
la pila del AMX o crashean el server.

---

## 4. Interfaces CEF (`server/cef`)

Una sola SPA (`server/cef/webviews/ui`) importa las vistas de
`server/cef/webviews/<feature>`. Componentes comunes en
`webviews/shared/src/ui.tsx`, colores `wz.*` en `webviews/ui/tailwind.config.js`.
Patrones y reglas de diseño: `server/cef/PATTERNS.md`.

**Build** (lo que lee el server, sale en `server/scriptfiles/cef/ui`):

```bash
cd server/cef && npm run build
```

**Ver en el navegador** sin el juego:

```bash
npm run dev --prefix server/cef/webviews/ui
```

En el navegador no existe `window.cef` (lo pone omp-cef dentro del juego), así
que hay que simularlo: un objeto con `on(event, cb)`, `off(event, cb)` y
`emit(event, ...args)`, y disparar a mano los eventos que mandaría el server
(`cef.on(...)` es por donde llegan los datos). Ejemplo completo:
`server/cef/webviews/auth/src/loginDemo.ts`. El puente está en
`webviews/shared/src/cef.ts`.

---

## 5. Launcher en desarrollo (`launcher/`)

```bash
cd launcher
npm run start       # tauri dev contra la IP de la config remota (producción)
npm run start:dev   # igual, pero con IP 127.0.0.1:7777 y sin sincronizar mods de R2
```

Las dos corren antes (`prestart`) `stage:warzone-banner`,
`build:warzone-client` (compila `warzone-client/` para `i686-pc-windows-msvc`) y
`copy:warzone-client` (`scripts/stage-warzone-asi.mjs`): deja el `.asi` en
`launcher/client-mods/updates/warzone.asi` y rearma `updates.json` partiendo del
publicado en R2. **No subas** ese `updates.json` ni el `.asi` a R2: eso lo hace el
dueño en un release.

**Lista blanca de scripts:** el launcher solo deja jugar si los `.asi`/`.cs`/`.lua`
de la carpeta del GTA están en una lista blanca (hashes de
`mods/updates/updates.json` y `mods/suggested/suggested.json` de R2, más
`launcher/script-whitelist.json`). `src-tauri/build.rs` además **embebe el MD5 del
`warzone.asi` recién compilado**, así tu `.asi` local pasa el chequeo aunque R2 no
lo conozca. Si cambiás `warzone-client` y no recompilás el launcher, el chequeo lo
rechaza.

**Llevar el `.asi` al juego:** con `start:dev` (`WZ_SKIP_MODS_SYNC=1`) el launcher
no pisa los archivos de mods con los de R2. Copiá
`launcher/client-mods/updates/warzone.asi` a la carpeta del GTA (junto a
`gta_sa.exe`) cada vez que lo recompiles. Con `npm run start` el launcher baja el de
R2 al pulsar JUGAR y reemplaza el tuyo.

Otras cosas que conviene saber (detalle en `CLAUDE.md`, sección Launcher):
`npx tauri` no anda en este workspace (usá `npm run tauri -- ...`); el exe de debug
reiniciado "como admin" queda en blanco; no agregues escrituras de registro, copias
de DLL/EXE ni input sintético al arrancar (Defender lo marcó como malware).

---

## 6. Cómo funciona `warzone.asi` (`launcher/warzone-client`)

1. El launcher **no inyecta nada**: ejecuta `gta_sa.exe -c -n -h -p` con variables de
   entorno (`WZ_SAMP_DLL`, `WZ_OMP_DLL`, `WARZONE_SPLASH_PATH`, `WZ_NET_ENABLE`).
2. El ASI loader del GTA (`vorbisFile.dll` + `vorbisHooked.dll`) carga `warzone.asi`.
   Sin esas variables, el `.asi` no hace nada (así se puede abrir el GTA solo).
3. Si ve `WZ_SAMP_DLL`, carga `samp.dll` (0.3.DL-R1) **sincrónico dentro del ASI
   loader** y `omp-client.dll` 600 ms después. Ese momento es un compromiso medido:
   es el único en que el puntero anda en las pantallas CEF (ver `CLAUDE.md`).
4. Muestra el splash y se registra en el server.

**Canales con el server** (RPC custom de RakNet):

| RPC | Sentido | Qué es |
|---|---|---|
| 222 | cliente → server | Beacon de autenticación del launcher (`net.rs`) |
| 223 | cliente → server | CEF listo (`net.rs`) |
| **224** | **server → cliente** | **WZ-UI**: comandos numerados (`ui.rs`; del lado Pawn, `WzUi_*` en `launcher_auth.pwn`). Ej.: 2 esconder modelo de arma, 3 stats de arma, 5 lista de autos custom, 6 handling, 7 comando de cliente, 9 estado de spawn, 10 íconos, 11 skins con paracaídas, 12 HUD, 13 mira de pilotos |
| 225 | cliente → server | Rotar arma del slot virtual (Q/E, `weapon_switch.rs`) |
| 226 | cliente → server | Autos custom cargados (`vehicles.rs`) |
| 227 | cliente → server | Comandos del cliente de SA-MP escritos en el chat WZ (`client_cmd.rs`) |
| 228 | cliente → server | Líneas que SA-MP escribe solo en el chat (`chat_forward.rs`) |
| 229 | cliente → server | Balas en el cargador para el HUD (`hud_native.rs`) |

**Regla de oro:** todo lo que corre por cuadro va en el hook de `Present`, entre
dos llamadas al checksum anti-trampas de SA-MP. Escribir en vehículos o peds sin
pasar por `samp_ac.rs` congela los controles del jugador o cierra el juego. Leé
"Anti-trampas de SA-MP 0.3.DL" en `CLAUDE.md` antes de tocar memoria del juego.

Compilar solo el `.asi`: `npm run build:warzone-client` en `launcher/`.

---

## 7. Qué toca producción (no hacerlo sin el dueño)

Todo esto afecta a jugadores reales o cuesta plata. **Avisale y esperá el OK.**

| Acción | Dónde | Por qué |
|---|---|---|
| `bash server/scripts/deploy/deploy-ec2.sh` | EC2 (AWS) | Reinicia el server en vivo. Necesita `wz.pem` y `db_credentials.inc`. `--dry-run` compila y arma el paquete sin subir (igual lee la config de la EC2 por SSH). |
| `bash web/deploy/deploy-web.sh` | EC2 (Apache) | Cambia la web pública. |
| Subir/borrar en R2 (`aws s3 ... --profile r2`) | Cloudflare R2 | El launcher de cada jugador baja de ahí `warzone.asi`, mods, config e updates. El orden de un release importa (ver `CLAUDE.md`). |
| `npm run release` / `publish:release` en `launcher/` | R2 | Necesita la clave de firma; un `latest.json` mal subido rompe el autoupdate de todos. |
| Editar `launcher/remote/config.json` y subirlo | R2 | Cambia IP/puerto/links de todos los launchers. |
| SSH a la EC2, Adminer de producción, `mysqldump` | EC2 | Datos reales de jugadores. |
| Cambios en AWS (instancia, security group, IP elástica) | AWS | Cuesta plata o corta el server. |
| Push a `main` | GitHub | Acordá con el dueño cómo integran (ramas/PR). |

En local podés hacer lo que quieras: compilar, romper tu base Docker, probar el
launcher con `start:dev`.

---

## 8. Secretos

- **Nunca** commitees `*.pem`, `*.ppk`, `*.key`, `.env*`, `db_credentials.inc` ni
  `/etc/wz-web/config.php` (están en `.gitignore`; revisá `git status` antes de
  commitear igual).
- MySQL de producción: `server/gamemodes/modules/db_credentials.inc` (plantilla
  `db_credentials.example.inc`). Solo lo usa el build `WZ_PROD=1` del deploy; si
  falta, el build falla con un `#error` y el deploy corta antes de empezar.
- RCON de producción: solo en la `config.json` de la EC2 (el deploy la conserva).
  La `server/config.json` del repo lo tiene vacío y apagado.
- Web: `/etc/wz-web/config.php` se crea solo en la EC2 la primera vez.
- R2/AWS: perfiles del AWS CLI en `~/.aws/` de cada uno, nunca en el repo.
- Firma del launcher: `~/.tauri/warzone-launcher.key` (solo el dueño).

Si ves una contraseña o token en el código o en un log, avisale al dueño en vez de
moverlo vos.
