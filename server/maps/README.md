# Biblioteca de mapas

Todos los mapeos que tenía el server (Texture Studio y el viejo `filterscripts/maps.pwn`) pasados a un formato legible, para usarlos como **referencia y piezas** al hacer mapas nuevos. **Nada de esto se carga en el juego.** Lo que se juega vive en `server/gamemodes/modules/maps/` (un archivo por condado; ver el skill `wz-maps`).

## Formato

`library/<carpeta>/<mapa>.json`: un objeto por línea.

```json
{
  "name": "Nueva-FAA", "kind": "map", "source": "tstudio/SavedMaps/Nueva-FAA.db",
  "edited": "2025-08-15", "author": "Hawk",
  "county": "TR", "counties": {"TR": 843, "LV": 2},
  "center": [114.2, 1907.0, 20.2], "bbox": [minx, miny, minz, maxx, maxy, maxz],
  "top_models": [[19868, 102], ...],
  "removed_buildings": [{"model": 16590, "pos": [x, y, z], "radius": 0.25}],
  "objects": [
    {"model": 11692, "pos": [x, y, z], "rot": [rx, ry, rz], "dd": 9999.0,
     "materials": [{"slot": 0, "model": 10756, "txd": "airportroads_sfse", "texture": "sf_junction5", "color": 0}],
     "texts": [{"slot": 0, "text": "...", "size": 130, "font": "Arial", "font_size": 25, "bold": 1,
                "font_color": 4294967295, "back_color": 0, "align": 1}]}
  ]
}
```

- `color`, `font_color` y `back_color` van como ARGB sin signo (`0xFF3C3C3C` = 4282137660).
- `dd`: distancia de dibujado, si no es la de siempre (300).
- Prefabs (`kind: "prefab"`): coordenadas **relativas** a su origen; `z_offset` es la altura que Texture Studio le suma al apoyarlo.
- `counties`: cuántos objetos caen en cada condado. Un mapa puede contar en dos porque los polígonos de los boundaries se pisan. `OUT` = fuera de todos y `INT` = caja de interior (z > 500).

**Carpetas:** `ls`, `sf`, `lv`, `rc` (Red Country), `tr` (Tierra Robada), `interiors`, `archived` (fuera de los condados: no se usan), `prefabs`, `live` (el filterscript que estaba cargado).

## Herramientas

```bash
# volver a generar todo desde Texture Studio (tarda ~1 min: lee la tabla de texturas de tstudio.amx)
python -I server/scripts/maps/tstudio_import.py "<carpeta de Texture Studio>" server/maps --pawn "maps-filterscript=server/filterscripts/maps.pwn"

# llevar un mapa de la biblioteca a MapTogether (payload para la herramienta place) y traer de vuelta lo armado
python -I server/scripts/maps/maptogether.py to-place sf/barco.json --at X Y Z --rz 90 --out barco.place.json
python -I server/scripts/maps/maptogether.py from-list objetos.json --name "Mi base" --out server/maps/library/tr/mi-base.json

# pasar un mapa o un prefab a Pawn para el módulo (opcional: moverlo y girarlo)
python -I server/scripts/maps/library_to_pawn.py server/maps/library/ls/taskforce.json
python -I server/scripts/maps/library_to_pawn.py prefabs/torre-militar-01.json --at 120 1900 18 --rz 90
```

Los materiales salen de la tabla de texturas compilada en `tstudio.amx` (9065 entradas). Coinciden con los `.txt` exportados en el 98,8 % de los casos; el resto son ediciones hechas después del export.

## Referencias favoritas

El dueño las marcó como muy buenas. Sirven **solo de referencia** (no se cargan en el juego): para copiar estilo, piezas y texturas.

| Archivo | Qué es | Objetos | Para qué mirarla |
|---|---|---|---|
| `sf/barco.json` (= prefab `missouri`, export `USS-Missouri`) | USS Missouri en la bahía de SF. | 140 (68 de SA-MP) | Barco armado con piezas de GTA retexturizadas (`carrierxr` / `ws_shipmetal1`). |
| `tr/colmena.json` (= export `Vorkuta`) | Complejo "Vorkuta" / "Colmena" en el cruce TR-LV-RC (629, 882). | 252 (80 de SA-MP) | Base mediana compacta, con 16 edificios removidos. |

## Catálogo

"Vigente" = la versión más nueva de ese lugar. Las otras son versiones anteriores del mismo mapeo, útiles para comparar o rescatar piezas.

### Los Santos
| Archivo | Qué es | Objetos | Editado | Estado |
|---|---|---|---|---|
| `ls/3.json` | Base militar en la playa de Santa Maria (246, -1900): incluye el cartel "Base Militar - ZC by Hawk". | 629 | 2025-08 | vigente (el export `BaseMilitarLS` es la misma, más vieja) |
| `ls/baseusmc.json` | Base USMC al sur de los docks, sobre el mar (858, -2523). | 442 | 2025-05 | vigente |
| `ls/basedefinitiva.json` | Otra base en la costa de los docks (855, -2267), al norte de la USMC. | 339 | 2025-05 | vigente (`basedefinitiva-copia` = 2024) |
| `ls/puenteusmc.json` | Puente que une las bases de los docks (836, -2146). | 17 | 2025-03 | vigente |
| `ls/taskforce.json` | Base Task Force junto al aeropuerto de LS (1944, -2303). | 120 | 2025-06 | vigente |
| `ls/sapd-arp.json` | Comisaría SAPD de Pershing Square (1561, -1664). | 160 | 2024-06 | vigente |
| `ls/fach.json` | Base FACH en las colinas de Mulholland (2345, -618, en altura). | 58 | 2024-12 | vigente |
| `ls/borrador-01.json` | Prueba en Ocean Docks (2536, -2427). | 28 | 2024-06 | borrador |

### Las Venturas
| Archivo | Qué es | Objetos | Editado | Estado |
|---|---|---|---|---|
| `lv/aerolv.json` | Aeropuerto de LV convertido en base militar (1535, 1465). | 438 | 2025-06 | vigente |
| `lv/otanv2.json` | Base OTAN en el norte de LV (2131, 2433). | 305 | 2024-11 | vigente |
| `lv/interiorotan.json` | Interiores de la base OTAN (2058, 2396, z 85: sobre el mapa, no es un interior de GTA). | 229 | 2024-11 | vigente |
| `lv/cml.json` | Base CML en el límite con Red Country (1443, 707). Cae en los dos condados. | 138 | 2024-12 | vigente |

### Tierra Robada
| Archivo | Qué es | Objetos | Editado | Estado |
|---|---|---|---|---|
| `tr/nueva-faa.json` | Base FAA en el aeródromo abandonado de Verdant Meadows (114, 1907). Llega a ~844 objetos en un solo lugar. | 844 | 2025-08 | vigente |
| `tr/baseusmc-vieja.json` | Base USMC anterior en el mismo aeródromo. | 856 | 2025-05 | vieja (reemplazada por Nueva-FAA) |
| `tr/baf.json` | Base BAF en el rancho de Toreno (-730, 905). | 681 | 2025-07 | vigente (antes `BaseToreno`) |
| `tr/fort-carson.json` | Fort Carson (-244, 1266). | 225 | 2025-05 | vigente |
| `tr/colmena.json` | "Colmena" / "Vorkuta" en el cruce TR-LV-RC (629, 882). Cae en tres condados. | 252 | 2025-03 | vigente |
| `tr/bigear.json` | Retoques en el radiotelescopio Big Ear (-271, 1467). | 27 | 2025-03 | vigente |

### San Fierro
| Archivo | Qué es | Objetos | Editado | Estado |
|---|---|---|---|---|
| `sf/schutzstaffel.json` | Base SS en el aeropuerto de SF (-1412, -230). Cae en SF y RC. Parte estaba en el filterscript viejo. | 674 | 2025-05 | vigente |
| `sf/barco.json` | USS Missouri en la bahía (-1304, 1187). Cae en SF y TR. | 140 | 2025-05 | vigente (= prefab `missouri`) |
| `sf/otan.json` | Base OTAN en Downtown SF (-1900, 476). | 52 | 2024-10 | vigente |
| `sf/usmc.json` | Tres objetos sueltos en los docks de SF. | 3 | 2025-12 | borrador |

### Red Country
| Archivo | Qué es | Objetos | Editado | Estado |
|---|---|---|---|---|
| `rc/schutzstaffel-nuevo.json` | Base SS nueva en las colinas de Flint County (-1072, -1171, z 126). El export `FANB.txt` tiene estas mismas coordenadas: está mal nombrado. | 355 | 2025-06 | vigente |
| `rc/fanb.json` | Base FANB al lado de la anterior (-1088, -1012): pocos objetos y muchos edificios removidos. | 11 | 2024-12 | vigente |
| `rc/nuevafaa.json` | Base FAA cerca de Fallen Tree / Hampton Barns (-569, -21). | 631 | 2025-06 | vigente |
| `rc/nuevazona.json` | Zona en Blueberry (-18, -282). | 414 | 2024-06 | vigente |
| `rc/chilliad.json` | Mapeo en Blueberry (35, -149). Pese al nombre, no está en el monte Chiliad. | 158 | 2024-12 | vigente |
| `rc/montgomery.json` | Montgomery (1304, 302). | 128 | 2024-10 | vigente |
| `rc/portaaviones.json` | Portaaviones (-200, -615). | 97 | 2024-11 | vigente (= prefab `portaaviones`) |
| `rc/sdn.json` | Base SDN (-543, -524). | 67 | 2025-05 | vigente |
| `rc/firewatch.json` | Torre de vigilancia en el bosque de Flint (-1352, -2330). | 47 | 2024-10 | vigente |
| `rc/fuerzasarmadasargentinas.json` | Cartel "Fuerza Aérea Argentina - XI Brigada Aérea" (945, -119), con 29 edificios removidos. | 22 | 2025-06 | vigente |

### Interiores
| Archivo | Qué es | Objetos |
|---|---|---|
| `interiors/aviontransporte.json` | Avión de transporte, caja a z 1954. | 4 |

### Archivados (fuera de los condados; no se usan)
Bases de clan en el mar, pasando el borde del mapa: `basebaf` (+ `basebaf-nueva`), `basecml`, `basetf`, `basess`, `baseccf` (+ `baseccf-copia` = VSRF), `basebasica` (FAA) y `refugio-principal-v1`. Portaaviones `portaaviones-baf`/`-ss`/`-faa`. Islas `isla` (4212 objetos), `islasnuevas`, `normandia` y `lv-base`. `pantallacarga` (escena de login). Sirven como referencia de bases completas: con `library_to_pawn.py --at` se pueden llevar a un lugar real.

### Prefabs (piezas para reutilizar)
- **Torres:** `torre-militar-01` a `-04`, `torre-militar-03-2`, `torreaeropuerto`, `torreexp-01`, `torre-prision-01`, `torreprueba`.
- **Puestos y barreras:** `puesto-guardia-01` (+ `-2`), `puestomilitar-01`, `puestoa51`, `barrera-1` a `-3`, `barricada-militar-01`.
- **Edificios:** `barraca`, `barracas`, `galponmilitar`, `galponmilitar2`, `edificiomilitar1`, `tienda-militar-01` y `-02`, `canchita`, `cqc` (zona de combate cerrado), `reaccion` / `reaccion1` / `reaccion2`.
- **Bases completas:** `basebasica` (442), `basebasicaarida` (441).
- **Barcos:** `barco` = `missouri`, `portaaviones`.
- **Banderas y carteles:** `ar-flag`, `banderaarg-v1`/`-v2`, `mastilargentina`, `banderavenezuela`, `uk-flag`, `cartelss`, `ss-logo`, `cartelnazi`, `banderanazi-edif`, `banneresvastica`, `esvastica-*`.
- **Efectos:** `fuego-01`, `humo-01`, `mancha-sangre-01`, `humano`, `normandia` / `normandiav2`, `puentev1`, `armyviska`.

### Filterscript viejo
`live/maps-filterscript.json`: los 497 objetos activos de `filterscripts/maps.pwn`, que se sacó del server. El campo `section` de cada objeto dice de qué bloque venía (Login, BASE CML, BASE BAF, BASE SS). Gran parte está fuera de los condados; la parte de SS es una versión intermedia de `sf/schutzstaffel`.

## Ojo al usarlos

- **El 53 % de los objetos son modelos agregados por SA-MP** (18631–19999: bloques, paredes, rejas). Hoy MapTogether los rechaza: si un lote de `place` trae uno, falla entero ("not in the mapper's game files"). Por eso `maptogether.py to-place` los deja afuera y avisa cuántos son.
- **Densidad:** la 0.3.DL admite 2000 objetos a la vez por jugador, compartidos con todo lo que haya cerca. Presupuesto por mapeo: unos 400 objetos, 600 como máximo. `nueva-faa` (844) se pasa.
- **Texto con tildes** (por ejemplo "AÉREA") viene en Windows-1252; los archivos `.pwn` del módulo están en ASCII.
