# Acto 0. Eventos a programar

Doce secuencias. Cada una se dispara con `/evento empezar <id>`. Los posts de capítulo (Apagón, La tregua, Tres frentes, La prueba llega tarde) no son eventos: se publican en Discord y no arrancan un combate.

En todas, el arranque y el cierre tienen la misma forma. Cambia el combate del medio.

Arranque: `/evento empezar <id>` publica la noticia de apertura y pasa el video de entrada. En `plataforma` ese video es el trailer de la temporada, un minuto, y no hay otro antes. Cinco segundos después de que termina, el combate se abre solo. No hace falta otro comando. Mientras corre, no sale otro evento.

Cierre: se cumple el objetivo, o un administrador cierra con `/evento ganar <clan>`. Pasa el video de cierre, se publica la noticia de cierre, el ganador recibe su documento en la ODI y los demás clanes reciben el otro. `/evento cancelar` cierra sin ganador y sin documentos. `/evento seguir` corta un video trabado. Si el video ya terminó y faltan los cinco segundos, seguir abre el combate en ese momento.

| Id | Capítulo | Cinemáticas | Empieza | Objetivo | Termina |
|---|---|---|---|---|---|
| `plataforma` | 1. Apagón | Entrada: trailer de la temporada, un minuto. Cierre: la cinta en Ocean Docks y los tres tonos. | La cinta está en la sala de radio de la plataforma. Hace falta el mapa propio. | Una persona carga la cinta. Si muere, queda en el suelo. La baja en bote y la entrega en Ocean Docks. | Gana el clan que la entrega. La noticia cuenta los tres tonos. Al ganador se le abre el aviso del último camión. A los demás, que la columna son los generadores. |
| `convoy` | 1. Apagón | Entrada: la columna sale del puerto de Los Santos. Cierre: el último camión detenido en la ruta. | La columna sale del puerto hacia el norte. El archivo va en el último camión. | Se entrega el camión, o se saca la caja si el camión se destruye. Si la caja se pierde, no hay ganador. | Gana quien pone la caja a salvo. La noticia cuenta que las explosiones fueron internas. Al ganador se le abre el búnker, y que la página ya no está. A los demás, que en el búnker están los papeles. |
| `bunker` | 1. Apagón | Entrada: la presa de noche. Antes de la pelea se abre el búnker. Cierre: la sala del libro. | La OTAN vuelve a Land Act a plantar un mando. | No hay objeto. Se pelea el búnker. Gana quien lo sostiene al cerrar. | Cierra el capítulo. La noticia cuenta la página arrancada y el parte de la OTAN. Al ganador se le abre la antena y que hay que sacar el registro. A los demás, que hay que callar la antena. |
| `antena` | 2. La tregua | Entrada: la colina al norte de Las Venturas emitiendo. Cierre: el silencio en la antena. | La orden con cabecera FSMP ya está al aire. | El registro del transmisor se saca de la colina y se entrega fuera. Ocupar la antena no alcanza. | Gana quien entrega el registro. La noticia cuenta que el sello es viejo. Al ganador se le abre el técnico, y que tiene que llegar vivo. A los demás, que el hombre vale vivo o muerto. |
| `tecnico` | 2. La tregua | Entrada: la salida de los alojamientos de la presa. Cierre: la casa de Palomino. | El técnico sale de Land Act hacia Palomino Creek, fuera de la calle principal. | Es un hombre, no una caja. Tiene que entrar vivo a la casa. Si muere, no hay ganador. El pueblo no se destruye. | Gana quien lo entrega vivo. La noticia es su declaración: credenciales falsas, sin parches, sin nombre. Al ganador se le abre Bayside, y que no hay camión. A los demás, que por ahí pasa una columna de suministros. |
| `frontera` | 2. La tregua | Entrada: las garitas de Bayside. Cierre: el corredor abierto. | La OTAN cruza por Bayside, sobre El Quebrados. | No hay objeto. Se sostiene el cruce. Perseguir un vehículo no gana. | Gana quien sostiene el paso al cerrar. La noticia cuenta que el norte volvió a la guerra. Al ganador se le abre el galpón de Blueberry y la chapa del lote. A los demás, que es un depósito de munición. |
| `blueberry` | 3. Tres frentes | Entrada: el pueblo todavía en pie. Cierre: la chapa fuera del galpón. | En un galpón de Blueberry está el lote. | La chapa se saca del galpón y se entrega fuera del pueblo. Si el galpón se quema con la chapa adentro, no hay ganador. El pueblo no se arrasa. | Gana quien entrega la chapa. La noticia cuenta que la serie es la de Land Act y la compra es civil. Al ganador se le abre Easter Basin y que la caja es la página. A los demás, que el barco saca armas o plata. |
| `easter` | 3. Tres frentes | Entrada: el muelle de Easter Basin. Cierre: el barco que no zarpa. | Un correo va a salir por mar desde San Fierro. No es Ocean Docks. | Una caja. Se entrega en el puerto. Si el barco zarpa con la caja, no hay ganador. | Gana quien la deja en tierra. La noticia lee la página: contratista externo, ref. CERO. Al ganador se le abre la carretera de Bone County, y que no hay carga que robar. A los demás, que las columnas van cargadas. |
| `carretera` | 3. Tres frentes | Entrada: las dos columnas en Bone County, hacia Las Venturas. Cierre: el paso. | Las columnas se van a ver en la carretera. | No hay caja. Se sostiene el paso. Ir detrás de los vehículos no gana. | Gana quien sostiene el paso cuando se cruzan. La noticia cuenta que el desierto ya es la misma guerra. Al ganador se le abre la casa, con la dirección, y que adentro hay una nota. A los demás, la misma dirección, y que adentro hay armas y plata. |
| `casa` | 4. La prueba llega tarde | Entrada: el exterior de la casa. Cierre: la caja ya fuera. | Interior en [dirección]. No es un lugar nuevo del mapa. | Una caja. Se saca de la casa y se entrega afuera. Quedarse adentro no gana. | Gana quien la saca. La noticia es la nota: por qué cortaron la presa, los tres tonos y las credenciales. Al ganador se le abre Market, y que la copia no se rompe. A los demás, que es un parte de una coalición. |
| `market` | 4. La prueba llega tarde | Entrada: el cruce hacia el depósito de Market. Cierre: el depósito, y enseguida el parte oficial. | Un hombre lleva la copia al depósito de prensa de Market. | La caja se entrega en el depósito. Romperla no gana. | Gana quien la entrega. Se publican el parte de la tarde y la noticia del combate. Al ganador se le abre Fort Carson, y que no se arrasa. A los demás, que hay que pegarle a la columna de la OTAN antes de que salga. |
| `fortcarson` | 4. La prueba llega tarde | Entrada: la entrada del fuerte, todavía en pie. Cierre: la entrada tomada, sin ruina. | Las tres coaliciones ya están en marcha. El combate es la entrada. | No hay objeto y no se destruye el fuerte. Se sostiene la entrada. | Gana quien la sostiene al cerrar. La noticia cierra el Acto 0. No hay otro documento ni otro combate. |

## Guion audiovisual

Los veinticinco videos son una sola historia, contada en orden. Quien los vea seguidos tiene que entender qué pasó en Land Act, por qué tres ejércitos terminaron en guerra y qué se perdió en el camino, sin haber leído nada más.

### Cómo se lee

Cada video tiene tres cosas.

- **Rótulo.** Lo que aparece escrito en pantalla, como en la tarjeta de una misión: el día y el lugar. Al empezar un capítulo, también el nombre del capítulo.
- **Escena.** Lo que se ve, contado como en un libro. Es la guía para quien graba. Dice qué hay en el plano y por qué importa.
- **Voz.** Lo que se escucha y se lee abajo, como subtítulo. Es literal.

### La voz

Habla siempre la misma persona. Nunca aparece en pantalla. Es alguien de la ODI que, tiempo después, ordena los papeles que trajeron las compañías y cuenta lo que pasó en esos ocho días. Habla en pasado, sin apuro, como quien ya sabe cómo terminó. No grita, no festeja, no dice quién ganó cada pelea. Sabe que la guerra volvió, y cuenta cómo.

La voz puede grabarse con un locutor o dejarse solo como subtítulo.

### Reglas que no se rompen

- El video nunca muestra la pelea. La escena llega hasta el combate y se corta a negro. Cinco segundos después, el combate empieza solo.
- Un cierre puede contar adónde fue la historia después, pero nunca qué había que hacer ahí. Eso solo lo sabe el ganador, por el documento de la ODI.
- El nombre CERO se lee por primera vez en el cierre de Easter Basin. Antes, nadie lo dice.
- La dirección de la casa no aparece. Si un papel la muestra, va tapada.
- No se ven caras de quienes pusieron las cargas, ni banderas en sus manos.
- Se graba sin radar, sin chat, sin arma en mano y sin nombres sobre los jugadores.

---

## Intro. Temporada y primer combate

La temporada se ordena por capítulos. Cada capítulo avanza con eventos canónicos, que mueven la historia. Entre un canónico y el siguiente hay mini eventos, que también son historia pero la siguen en vez de moverla.

La intro es el primer canónico. Todavía no pasó nada en el juego, así que no cuenta una pelea anterior: cuenta la noche de la represa, explica quiénes son las compañías y las deja frente a la plataforma. Es el arranque de la temporada y el primer combate en el mismo evento.

En la intro, además de Rótulo, Escena y Voz, aparece **Sonido** cuando el audio cuenta algo que la imagen no.

### Lo que vive el jugador

1. Un administrador escribe `/evento empezar plataforma`. Se publica la noticia de apertura.
2. Pasa el trailer `a0_acto0`. Dura 1:06, con sonido y sin controles.
3. Durante cinco segundos se ve la tarjeta de misión. Los jugadores quedan congelados.
4. Empieza el combate.
5. Cuando la cinta llega a Ocean Docks, pasa el cierre `a0_plataforma_out`, se publica la noticia de cierre y se reparten los documentos.

### Trailer. Incidente Land Act

Archivo `a0_acto0`. Dura 1:06.

**0:00 a 0:07**

Escena: negro. Se oye agua contenida, un rumor grave que no para. Aparece la Represa Land Act de noche, entera, con todas sus luces. La cámara baja despacio por el muro, como si midiera la altura. Es algo que nadie se imagina apagado.

Voz: "Esta guerra no empezó con un disparo. Empezó con una presa."

**0:07 a 0:16**

Rótulo: SAN ANDREAS. SEXTO MES DE TREGUA ENTRE LA OTAN, LA FSMP Y LA OSN.

Escena: la cámara sigue los cables que salen de la presa y se pierden en el desierto. Una base de la OTAN con los reflectores encendidos. Un depósito con los portones abiertos. Una ruta vacía. Nadie dispara. Todo vive de la misma luz.

Voz: "Land Act alimentaba todo lo que la OTAN tenía en San Andreas. La tregua llevaba seis meses. Nadie la firmó para vivir en paz."

**0:16 a 0:26**

Escena: adentro de la represa, la sala de turbinas. Pasillos de metal y un zumbido parejo. Las cargas ya están pegadas a las compuertas. Al fondo del pasillo, una silueta se aleja de espaldas y la cámara no la sigue. Un segundo de quietud. La primera explosión revienta las compuertas. La segunda, el cuarto eléctrico.

Voz: "Una noche, alguien que ya estaba adentro dejó las cargas. Primero las compuertas. Después, el cuarto eléctrico."

**0:26 a 0:37**

Escena: afuera, la presa se apaga de arriba abajo. Después la base, el depósito, la ruta. Al final, la costa de Los Santos se queda negra contra el mar.

Sonido: una radio militar pide dos veces que la estación se identifique. Nadie contesta.

Voz: "En unas horas no quedó una luz. Nadie firmó el golpe, así que cada capital le puso la bandera de las otras dos."

**0:37 a 0:45**

Escena: amanece sobre Los Santos a oscuras. Por las rutas no pasa ningún ejército. Pasan camionetas sin insignia y grupos armados con ropa de todos los colores. Se mueven rápido y no se saludan.

Voz: "Esa mañana los ejércitos no se movieron. Se movieron las compañías, a sueldo, detrás de lo que de pronto valía algo."

**0:45 a 0:52**

Escena: tormenta sobre el mar. En el horizonte negro, una sola cosa sigue encendida: la plataforma K-4. La cámara cruza la lluvia, entra por la ventana de la sala de radio y se queda sobre la consola. Hay un grabador, todavía girando.

Voz: "Mar adentro, la plataforma K-4 tenía su propia energía. Su radio había grabado toda la noche."

**0:52 a 0:57**

Rótulo: CINTA K-4. NOVENTA SEGUNDOS ANTES DEL APAGÓN.

Escena: el grabador, quieto en el plano.

Sonido: estática. Tres tonos limpios, iguales y separados. La estática vuelve. No hay voz.

**0:57 a 1:01**

Escena: las olas. Dos o tres botes salen de la costa hacia la luz de la plataforma, saltando contra la tormenta. No se ve quién va adentro. Corte a negro.

Voz: "Tres tonos, sin voz y sin bandera. Esa cinta todavía estaba en el mar."

**1:01 a 1:06**

Rótulo, sobre negro: INCIDENTE LAND ACT. Debajo, más chico: ACTO 0.

Sonido: el rumor de agua del principio, y después silencio.

### Tarjeta de misión

No es parte del video. Se muestra durante los cinco segundos que hay entre el final del trailer y el combate, como la pantalla de carga de una misión.

- CAPÍTULO 1. APAGÓN
- DÍA 1. PLATAFORMA K-4, FRENTE A LOS SANTOS
- La cinta está en la sala de radio. Bájenla al agua y llévenla a Ocean Docks. Si quien la carga cae, la cinta queda donde cayó.
- Cuenta: 5, 4, 3, 2, 1.

Pendiente: hoy el servidor solo avisa en el chat que el combate empieza en cinco segundos. Esta tarjeta todavía no está programada.

### Cierre. La cinta en tierra

Archivo `a0_plataforma_out`. Dura 0:34. Clima: la tormenta se va.

**0:00 a 0:08**

Escena: un bote salta sobre las olas, de vuelta. Atrás, K-4 se achica, todavía encendida. La lluvia empieza a aflojar.

Voz: "La cinta bajó de K-4 en un bote, contra la tormenta, y llegó a Ocean Docks."

**0:08 a 0:20**

Escena: un galpón de Ocean Docks con la puerta entornada. Sobre un cajón hay un grabador a batería. Alguien aprieta play. No se le ve la cara.

Sonido: estática, los tres tonos, un salto en la cinta y el zumbido de la presa que se corta en seco.

Voz: "La escuchamos entera. Tres tonos sin voz. Un minuto y medio de nada. Y después, Land Act desapareciendo del aire."

**0:20 a 0:28**

Escena: un parte con membrete sobre una mesa. Una mano tacha un párrafo y escribe al margen una sola palabra: INTERFERENCIA.

Voz: "Las capitales lo archivaron como interferencia. Ningún parte ya escrito iba a cambiar por tres tonos sin bandera."

**0:28 a 0:34**

Escena: amanece sobre el puerto de Los Santos, a oscuras. Las grúas están quietas. En el muelle, alguien empieza a ordenar una fila de camiones.

Voz: "Para publicar ese parte, la OTAN necesitaba luz. Y la luz iba a salir de este puerto."

### Guía de grabación

#### Antes de grabar

- **Herramienta de rodaje.** El servidor no tiene freecam ni comandos para fijar la hora y el clima o poner una explosión a pedido. `/cambiarclima` elige uno al azar y no sirve para esto. Hace falta un modo de rodaje que permita: freecam con movimiento suave, hora y clima fijos, explosiones en un punto, apagar y prender luces puestas como objetos, y actores y vehículos sin nombre encima.
- **Mapa de K-4.** La plataforma y su sala de radio son mapa propio. Tienen que estar terminados antes de grabar, porque el trailer entra por la ventana de la sala.
- **Pantalla limpia.** Sin HUD, radar, chat, nombres sobre los jugadores ni arma en mano.
- **Formato.** 1920x1080 a 30 cuadros. Se entrega en WebM, con video VP9 y audio Opus. Rótulos y subtítulos van quemados en la edición.
- **Pasadas.** Grabar cada toma tres veces y dejar dos segundos de aire antes y después.

#### Trailer

| Toma | Tiempo | Lugar | Hora y clima | Cámara | En escena |
|---|---|---|---|---|---|
| 1 | 0:00 a 0:07 | Frente del muro de la represa | 00:00, despejado (1) | Baja despacio desde arriba del muro hasta el agua | Todas las luces de la presa encendidas |
| 2 | 0:07 a 0:16 | Cables de la presa, base, depósito y ruta | 00:00, despejado (1) | Tres planos cortos que siguen los cables | Base con reflectores, portones abiertos, ruta sin tráfico |
| 3 | 0:16 a 0:26 | Sala de turbinas, el interior que trae el juego | Interior | Travelling lento por el pasillo y plano fijo para las explosiones | Cargas pegadas a las compuertas, una persona de espaldas al fondo, dos explosiones en orden |
| 4 | 0:26 a 0:37 | Presa, base, depósito y costa de Los Santos | 01:00, despejado (1) | Planos abiertos y fijos | Las luces que se apagan |
| 5 | 0:37 a 0:45 | Calles y rutas de Los Santos | 06:00, nublado (9) | Plano a la altura de la calle; los vehículos pasan | Camionetas sin insignia, grupos con ropa variada, ningún uniforme de coalición |
| 6 | 0:45 a 0:52 | Mar frente a Los Santos, K-4 y sala de radio | 04:00, tormenta (8) | Avanza sobre el agua hacia la plataforma y entra por la ventana | Plataforma encendida, consola con grabador |
| 7 | 0:52 a 0:57 | Sala de radio de K-4 | 04:00, tormenta (8) | Plano fijo y cerrado sobre el grabador | El grabador |
| 8 | 0:57 a 1:01 | Mar entre la costa y K-4 | 04:00, tormenta (8) | Bajo sobre el agua; los botes pasan cerca | Dos o tres botes rápidos sin insignia, tripulantes de espaldas o lejos |

- **Toma 3.** No mostrar caras ni ropa con insignia. La persona del fondo sale de cuadro antes de las explosiones.
- **Toma 4.** El juego no apaga las luces de la ciudad. Las luces de la base y del depósito se ponen como objetos y se borran en cámara. La presa y la costa se oscurecen en la edición, por zonas.
- **Toma 7.** La cámara del juego no hace planos muy cerrados. Si el grabador no se lee bien, se reemplaza por un inserto: una imagen hecha aparte con el mismo estilo que las de la ODI.

#### Cierre

| Toma | Tiempo | Lugar | Hora y clima | Cámara | En escena |
|---|---|---|---|---|---|
| 1 | 0:00 a 0:08 | Mar entre K-4 y Ocean Docks | 05:00, lluvia que afloja (16) | Sigue al bote desde atrás; K-4 queda al fondo | Un bote, K-4 encendida |
| 2 | 0:08 a 0:20 | Galpón de Ocean Docks | 05:00, lluvia (16) | Plano fijo hacia la puerta entornada | Cajón, grabador, una persona de espaldas |
| 3 | 0:20 a 0:28 | Inserto | No aplica | Imagen fija con un acercamiento leve | Parte con membrete, párrafo tachado, INTERFERENCIA al margen |
| 4 | 0:28 a 0:34 | Puerto de Los Santos | 06:00, nublado (9) | Plano abierto desde arriba de las grúas | Grúas quietas, fila de camiones en el muelle |

#### Sonido

- **Los tres tonos** son la firma de toda la temporada y se repiten iguales cada vez que suenan. Son tres tonos de 1200 Hz, de medio segundo cada uno, con un segundo de silencio entre ellos y estática debajo.
- **La radio militar** de la toma 4 del trailer es una voz en inglés, con filtro de radio: "Land Act, identify. Land Act, identify." Después, solo estática.
- **El rumor de agua** abre y cierra el trailer. Es el mismo audio.

---

## Capítulo 1. Apagón

### convoy. Entrada

Archivo `a0_convoy_in`. Dura 0:40. Clima: tormenta.

Rótulo: DÍA 2. PUERTO DE LOS SANTOS.

**0:00 a 0:10**

Escena: el puerto, de día, sin una lámpara prendida. Los generadores de campaña suben a los camiones de adelante a fuerza de cadena. Soldados de la OTAN apuran a los conductores.

Voz: "Al día siguiente la OTAN armó una columna de generadores. Sin corriente en el norte no había mando. Y sin mando no podía decir en voz alta que la tregua se había roto."

**0:10 a 0:20**

Escena: la columna arranca hacia el norte. La cámara deja pasar los generadores, uno tras otro, y se queda con el último camión, más viejo que los demás, con la lona mal atada.

Voz: "Todos miraban los generadores. Nadie miraba el último camión."

**0:20 a 0:30**

Escena: adentro del último camión, entre las máquinas, una caja de metal sin rótulo. El viento levanta la lona y deja ver, un instante, carretes de cinta.

Voz: "Ahí, entre las máquinas, viajaban las cintas de la sala de compuertas. Las habían sacado de una bóveda a oscuras. Quien las subió no sabía lo que cargaba."

**0:30 a 0:40**

Escena: la columna se aleja por la ruta, bajo la tormenta. El último camión queda al final del plano, chico y solo.

Voz: "Si ese camión ardía, la caja tenía que salir del fuego. Si la caja se perdía, nadie iba a ver nunca cómo se apagó la presa."

### convoy. Cierre

Archivo `a0_convoy_out`. Dura 0:32.

**0:00 a 0:08**

Escena: el último camión, cruzado en la ruta y humeando. La caja de metal en la banquina, abollada y entera.

Voz: "La columna no llegó entera al norte. La caja sí llegó a tierra firme."

**0:08 a 0:20**

Escena: una pantalla chica, alimentada por una batería, en una oficina sin luz. Corre la cinta de compuertas. Las explosiones nacen adentro, en las compuertas, y después en el cuarto eléctrico. Nada entra desde afuera.

Voz: "La cinta mostraba lo que el parte callaba. Las explosiones no venían de afuera. Quien puso las cargas ya estaba adentro, o alguien le abrió la puerta. No había bandera. No había una cara."

**0:20 a 0:32**

Escena: oficiales de la OTAN miran la misma pantalla. Uno la apaga. Corte a la noche: luces de vehículos militares suben por el camino de la presa.

Voz: "La OTAN la leyó como la infiltración de una coalición rival, y la guardó. Esa misma noche volvió a Land Act. No para repararla. Para plantar un mando."

### bunker. Entrada

Archivo `a0_bunker_in`. Dura 0:40. Clima: niebla, de noche.

Rótulo: DÍA 2. NOCHE. REPRESA LAND ACT.

**0:00 a 0:10**

Escena: la presa muerta en la niebla, una mole oscura. Llegan camiones y se encienden reflectores portátiles. No son luces de obra. Son luces de cuartel.

Voz: "Land Act seguía muerta. La OTAN volvió igual, en la oscuridad, a ocupar lo que no podía arreglar."

**0:10 a 0:20**

Escena: la puerta del búnker de la presa, de acero, cerrada. Alguien la fuerza y se abre con un quejido. Adentro, un pasillo húmedo.

Voz: "En el búnker estaba el libro de turno de la noche del corte. Cada entrada, cada nombre, cada hora."

**0:20 a 0:30**

Escena: el pasillo termina en una sala con una mesa. Sobre la mesa, un libro cerrado. La cámara no lo abre.

Voz: "Quien tuviera ese libro tenía la última palabra sobre esa noche. Y quien tuviera el búnker, tenía el libro."

**0:30 a 0:40**

Escena: afuera, los reflectores barren la niebla. Siluetas toman posiciones sobre el dique.

Voz: "No había nada que llevarse. Había que quedarse."

### bunker. Cierre

Archivo `a0_bunker_out`. Dura 0:32.

**0:00 a 0:10**

Escena: la sala del libro. Alguien lo abre en la noche del corte. Donde tendría que estar la página, hay un borde rasgado.

Voz: "El libro estaba abierto en la noche del corte. La página no estaba. Solo quedaba el borde, arrancado con prisa."

**0:10 a 0:20**

Escena: un oficial copia, con lo que el libro todavía muestra, un texto que ya traía empezado.

Voz: "A la OTAN le alcanzó con lo que quedaba. Sabotaje desde adentro. Ayuda desde afuera. Tregua incumplida. El texto venía escrito desde el amanecer."

**0:20 a 0:32**

Escena: el parte sale del búnker en un sobre. Atrás, la presa vuelve a la oscuridad.

Rótulo: FIN DEL CAPÍTULO 1. APAGÓN.

Voz: "Nadie buscó la página en Land Act. Ya no estaba ahí. Esa noche terminó el apagón y empezó otra cosa: la explicación."

---

## Capítulo 2. La tregua queda en el papel

### antena. Entrada

Archivo `a0_antena_in`. Dura 0:44. Clima: despejado.

Rótulo: CAPÍTULO 2. LA TREGUA QUEDA EN EL PAPEL. Después: DÍA 3. NORTE DE LAS VENTURAS.

**0:00 a 0:10**

Escena: una sala de prensa de la OTAN. Un vocero lee un parte con membrete. Detrás, un mapa con flechas hacia las fronteras.

Voz: "Al día siguiente el parte salió con membrete. La OTAN llamó al corte una violación de la tregua y repartió la culpa entre la FSMP y la OSN. No mostró los tres tonos. No mostró las compuertas."

**0:10 a 0:20**

Escena: dos cuarteles, en dos mitades de la pantalla. En uno, la FSMP abre un armario de planes sellados. En el otro, la OSN prende sus radios. No se miran.

Voz: "La FSMP contestó sola: la tregua había sido el tiempo que la OTAN se tomó para inventarse un motivo. La OSN contestó por su cuenta. Las tres salieron convencidas de que les habían disparado primero."

**0:20 a 0:32**

Escena: una colina al norte de Las Venturas. Una antena emite, y sus luces rojas parpadean al ritmo de la transmisión. En el equipo, un papel con cabecera de la FSMP: una orden de movilización.

Voz: "Esa mañana una antena empezó a emitir una orden de movilización firmada por la FSMP. La OTAN la citó enseguida. Era la frase que le faltaba para cruzar sin parecer la agresora."

**0:32 a 0:44**

Escena: al costado del equipo, el registro del transmisor sigue grabando cada palabra que sale al aire.

Voz: "Callar la antena no iba a borrar lo que ya se había oído. La prueba estaba en el registro. Había que bajarlo de la colina."

### antena. Cierre

Archivo `a0_antena_out`. Dura 0:30.

**0:00 a 0:10**

Escena: la antena apagada. El viento mueve un cable suelto. El registro, afuera, en las manos de alguien que se aleja de la colina.

Voz: "La antena se calló. El registro bajó de la colina."

**0:10 a 0:22**

Escena: el autenticador de la orden, en primer plano. Alguien compara su serie con una tabla impresa. No coincide con la nueva.

Voz: "La cabecera era de la FSMP. El sello, no. Era de antes de la tregua, de cuando la FSMP todavía no había cambiado sus autenticadores. Quien armó esa orden tenía un papel viejo y solo necesitaba que se oyera."

**0:22 a 0:30**

Escena: en una sala de la OTAN, el parte sigue citando la orden. Nadie tiene la tabla nueva.

Voz: "La OTAN no tenía la tabla nueva, y siguió citando la orden como si acabara de salir de un cuartel. Esa misma tarde, en la presa, un hombre hizo una valija."

### tecnico. Entrada

Archivo `a0_tecnico_in`. Dura 0:42. Clima: niebla.

Rótulo: DÍA 3. TARDE. ALOJAMIENTOS DE LAND ACT.

**0:00 a 0:10**

Escena: los alojamientos del personal de la presa. Un hombre de mediana edad cierra una valija chica y sale sin uniforme.

Voz: "No vamos a escribir su nombre. Era técnico de Land Act. La noche del corte no estaba de turno."

**0:10 a 0:22**

Escena: un recuerdo, en un plano corto y sin color. Un pasillo de la presa, dos días antes. Un grupo con credenciales de Land Act pasa al lado del técnico. Ninguno lleva parche. Uno mira hacia el cuarto eléctrico sin leer el cartel.

Voz: "Dos días antes se había cruzado en un pasillo con el equipo que entró a la presa. Los vio de cerca. Era, en todo San Andreas, la única persona que podía decirlo."

**0:22 a 0:32**

Escena: el hombre va por un camino de tierra, lejos de la calle principal. A lo lejos, Palomino Creek, entero, con ropa colgada en los patios.

Voz: "Lo llevaban a una casa de Palomino Creek, por los caminos de atrás. Un testigo muerto no declara. Un pueblo arrasado tampoco."

**0:32 a 0:42**

Escena: la casa, chica, al final del pueblo, con la puerta gastada.

Voz: "Tenía que llegar vivo."

### tecnico. Cierre

Archivo `a0_tecnico_out`. Dura 0:32.

**0:00 a 0:08**

Escena: el técnico cruza la puerta y se sienta. Le tiemblan las manos. Afuera, el pueblo sigue igual.

Voz: "Llegó vivo. Habló poco."

**0:08 a 0:20**

Escena: sobre la mesa, el dibujo que él mismo hace de las credenciales. Un número corto. Un prefijo que no existe en la presa. Ningún parche al lado.

Voz: "Las credenciales que vio tenían un número más corto que el registro de la OTAN, y un prefijo que en la presa no existe. No llevaban parches de la FSMP. Ni de la OSN. Ni de nadie."

**0:20 a 0:32**

Escena: el hombre señala, en un plano de la presa, el cuarto eléctrico.

Voz: "Uno de ellos había ido directo al cuarto eléctrico, sin mirar el cartel. Era un solo testigo, y no acusaba a ningún estado. Las capitales no reabrieron el parte por él. Las columnas ya iban hacia la frontera."

### frontera. Entrada

Archivo `a0_frontera_in`. Dura 0:40. Clima: nublado.

Rótulo: DÍA 4. BAYSIDE, SOBRE EL QUEBRADOS.

**0:00 a 0:10**

Escena: tres columnas por tres caminos distintos, hacia el norte. Cada una con su bandera. Todavía no se cruzan.

Voz: "Ninguna de las tres citó al técnico. Ni el sello viejo. Ni los tres tonos. Cada una marchaba con su propia versión, y en las tres había empezado la otra."

**0:10 a 0:22**

Escena: las garitas de Bayside, sobre el río. Un puente, un corredor angosto, barreras bajas. Del otro lado, El Quebrados.

Voz: "La pelea que iba a cerrar el norte no volvió a la presa. Fue en este cruce. Quien lo tuviera decidía por dónde entraba la guerra."

**0:22 a 0:32**

Escena: un blindado pasa de largo por el corredor. La cámara no lo sigue. Se queda en la garita.

Voz: "No había un camión que decidiera nada. Había un paso."

**0:32 a 0:40**

Escena: la barrera de la garita, sola, con el viento.

Voz: "Y había que sostenerlo."

### frontera. Cierre

Archivo `a0_frontera_out`. Dura 0:30.

**0:00 a 0:10**

Escena: el corredor abierto. Las barreras arrancadas. Tropas que cruzan en los dos sentidos, ya sin orden.

Voz: "La OTAN pasó. La FSMP y la OSN contestaron. Desde ese día, el norte dejó de ser una línea de garitas."

**0:10 a 0:20**

Escena: tres salas de radio, tres oficiales, cada uno dictando su parte del día.

Voz: "Esa noche, cada capital cerró la jornada diciendo que se había defendido."

**0:20 a 0:30**

Escena: la ruta del sur, vacía. Al final, un pueblo con un tanque de agua y un galpón grande.

Rótulo: FIN DEL CAPÍTULO 2. LA TREGUA QUEDA EN EL PAPEL.

Voz: "El norte ya estaba en guerra. Pero lo que voló la presa había tenido que salir de algún lado. Y había salido de un pueblo."

---

## Capítulo 3. Tres frentes

### blueberry. Entrada

Archivo `a0_blueberry_in`. Dura 0:42. Clima: despejado.

Rótulo: CAPÍTULO 3. TRES FRENTES. Después: DÍA 5. BLUEBERRY.

**0:00 a 0:10**

Escena: Blueberry de día. Chicos en bicicleta, un camión de reparto, una iglesia con la puerta abierta.

Voz: "Blueberry era un pueblo de los que no salen en los mapas militares. En los años que vienen va a quedar en escombros. Ese día, todavía no."

**0:10 a 0:22**

Escena: un galpón de chapa en las afueras. Adentro, cajas de madera con detonadores, ordenadas como mercadería.

Voz: "En un galpón de las afueras estaba el resto del material. Detonadores iguales a los que habían sobrado en Land Act. Alguien los guardó ahí, entre la gente, donde nadie mira."

**0:22 a 0:32**

Escena: atornillada a una de las cajas, una chapa metálica con la serie del lote grabada.

Voz: "Una caja tenía una chapa de lote. Esa chapa decía de dónde había salido todo. Si el galpón ardía con ella adentro, no quedaba nada que leer."

**0:32 a 0:42**

Escena: la calle del pueblo, quieta. El galpón, al fondo.

Voz: "El combate era el galpón. El pueblo tenía que seguir en pie."

### blueberry. Cierre

Archivo `a0_blueberry_out`. Dura 0:32.

**0:00 a 0:10**

Escena: la chapa, ya fuera del pueblo, sobre el capó de un auto. Atrás, Blueberry entero.

Voz: "La chapa salió del pueblo. La serie era la misma que la de los restos encontrados dentro de Land Act."

**0:10 a 0:22**

Escena: una factura doblada, encontrada junto a la chapa. La fecha es de meses atrás. El concepto dice demolición civil. El nombre de la sociedad queda fuera de foco.

Voz: "Se había comprado meses antes, como material de demolición civil. La sociedad que pagó no era de la OTAN, ni de la FSMP, ni de la OSN. Y nunca volvió a aparecer en ningún registro."

**0:22 a 0:32**

Escena: en un cuartel, un oficial lee la factura y la guarda en un cajón.

Voz: "Los cuarteles dijeron que el material les había sido robado. Una factura sin bandera los dejaba peor que un robo. Mientras tanto, en San Fierro, alguien esperaba un barco."

### easter. Entrada

Archivo `a0_easter_in`. Dura 0:40. Clima: lluvia.

Rótulo: DÍA 6. EASTER BASIN, SAN FIERRO.

**0:00 a 0:10**

Escena: lluvia sobre los muelles de San Fierro. Grúas, contenedores, un carguero amarrado con los motores en marcha.

Voz: "En Easter Basin, un correo llevaba días esperando un hueco para salir por mar. Llevaba una caja que no podía quedarse en San Andreas."

**0:10 a 0:22**

Escena: el correo, un hombre de impermeable, con una caja chata bajo el brazo, espera bajo un techo de chapa. Mira el barco. Mira la hora.

Voz: "Adentro iba la página arrancada del libro de la presa. La que faltaba en el búnker. Lo que dijera esa página se iba a ir con el barco."

**0:22 a 0:32**

Escena: las amarras del carguero, tensas. Un marinero suelta la primera.

Voz: "Si el barco zarpaba, la página no volvía. Si la caja quedaba en tierra, se podía leer."

**0:32 a 0:40**

Escena: el muelle, la caja, el barco, la lluvia.

Voz: "No era Ocean Docks. No era la plataforma. Era este muelle, y esta mañana."

### easter. Cierre

Archivo `a0_easter_out`. Dura 0:36.

**0:00 a 0:08**

Escena: el carguero sigue amarrado. La caja, abierta sobre un pallet mojado.

Voz: "El barco no zarpó. La caja quedó en tierra."

**0:08 a 0:20**

Escena: la página, al lado de una foto del borde que quedó en el búnker. Los dos bordes encajan.

Voz: "El borde coincidía con el del libro. Las primeras líneas eran del turno de la presa: nombres que cualquiera podía buscar. La última línea, no."

**0:20 a 0:36**

Escena: la última línea, en primer plano, legible por primera vez: CONTRATISTA EXTERNO. REF. CERO. Nada al lado. Ninguna bandera. Silencio.

Voz: "Contratista externo. Referencia: Cero. No decía una coalición. No decía un apellido. Era un nombre que no le servía a ninguna capital, porque todas ya habían elegido a quién culpar."

### carretera. Entrada

Archivo `a0_carretera_in`. Dura 0:40. Clima: tormenta de arena.

Rótulo: DÍA 6. TARDE. BONE COUNTY.

**0:00 a 0:10**

Escena: tormenta de arena sobre la ruta de Bone County. Dos columnas avanzan de frente hacia Las Venturas, cada una por su carril, todavía lejos.

Voz: "Esa misma tarde, las columnas se vieron de frente en el desierto. Una era de la OTAN. La otra salía de los planes que la FSMP y la OSN habían guardado durante la tregua."

**0:10 a 0:22**

Escena: las lonas de los camiones, cerradas y flojas. No hay carga que valga la pena.

Voz: "No llevaban nada que decidiera el día. Llevaban el choque. Las dos sabían que la otra no iba a dar media vuelta."

**0:22 a 0:32**

Escena: el punto de la ruta donde se van a cruzar, un paso entre rocas. La cámara se queda ahí.

Voz: "Correr detrás de los camiones no servía. Lo que importaba era el paso, en el momento en que se cruzaran."

**0:32 a 0:40**

Escena: el polvo tapa el sol.

Voz: "Quien sostuviera ese paso iba a decir de qué lado había quedado el desierto."

### carretera. Cierre

Archivo `a0_carretera_out`. Dura 0:32.

**0:00 a 0:10**

Escena: las columnas se cruzan, se disparan y siguen. El paso queda en pie.

Voz: "Se cruzaron, y ninguna dio media vuelta. El desierto dejó de ser una noticia aparte. El norte, la costa y el desierto eran el mismo día."

**0:10 a 0:20**

Escena: entre los restos de la ruta, un camión vacío. En el asiento, un papel doblado. Hay una dirección escrita, tapada en la toma.

Voz: "En uno de los camiones quedó un papel con una dirección. No era una base. Era una casa."

**0:20 a 0:32**

Escena: una casa sola, entre la niebla que empieza a caer.

Rótulo: FIN DEL CAPÍTULO 3. TRES FRENTES.

Voz: "Lo que faltaba encontrar ya no iba a parar ninguna columna. Pero podía decir por qué alguien había querido esta guerra."

---

## Capítulo 4. La prueba llega tarde

### casa. Entrada

Archivo `a0_casa_in`. Dura 0:38. Clima: niebla.

Rótulo: CAPÍTULO 4. LA PRUEBA LLEGA TARDE. Después: DÍA 7.

**0:00 a 0:10**

Escena: una casa común, en una calle común. Persianas bajas. Ningún cartel.

Voz: "No era un lugar nuevo. Era una casa como cualquier otra. Esa semana habían entrado hombres sin parches, y no habían vuelto a salir de día."

**0:10 a 0:20**

Escena: la puerta, cerrada. La cámara no entra.

Voz: "Adentro no se pelea como en la presa. Son pasillos, puertas, una escalera. Cuartos chicos."

**0:20 a 0:30**

Escena: por una ventana, apenas, una caja sobre una mesa, junto a una lámpara a batería.

Voz: "Sobre una mesa había una caja. Adentro, una nota que nadie escribió para que la leyéramos nosotros."

**0:30 a 0:38**

Escena: la casa, en la niebla.

Voz: "La caja tenía que salir. Quedarse adentro no servía de nada."

### casa. Cierre

Archivo `a0_casa_out`. Dura 0:42.

**0:00 a 0:06**

Escena: la caja, en la vereda. La puerta de la casa queda abierta y oscura.

Voz: "La caja salió."

**0:06 a 0:18**

Escena: la nota, escrita a mano en una hoja cuadriculada.

Voz: "Land Act no fue un castigo, decía. La tregua iba a dejar el mapa quieto, con la OTAN arriba y las otras dos rearmándose. Y en un mapa quieto no había lugar para nadie más."

**0:18 a 0:28**

Escena: sigue la nota. Al margen, tres rayas cortas dibujadas a lápiz.

Voz: "El corte tenía que reabrir una guerra de columnas, y que fuera larga. Los tres tonos fueron la señal. Tonos, porque una voz se habría podido reconocer."

**0:28 a 0:36**

Escena: abrochada a la nota, la foto de una credencial de Land Act con el nombre tapado con cinta.

Voz: "Las credenciales habían salido de una placa fotografiada. Por eso el técnico vio un número que no existía."

**0:36 a 0:42**

Escena: la última línea de la nota, con la letra temblando.

Voz: "La última línea no daba ninguna orden. Tenía miedo. Si las capitales quemaban el mapa, no iba a quedar tablero para nadie."

### market. Entrada

Archivo `a0_market_in`. Dura 0:38. Clima: nublado.

Rótulo: DÍA 8. MARKET, LOS SANTOS.

**0:00 a 0:10**

Escena: columnas en marcha en el horizonte de la ciudad. Nadie las detiene.

Voz: "La nota no paró a las columnas. Ningún papel iba a pararlas ya."

**0:10 a 0:22**

Escena: un hombre cruza Los Santos a pie, de espaldas, con una caja contra el pecho. Esquiva una patrulla.

Voz: "Al día siguiente, un hombre cruzó la ciudad con una copia. No iba a un cuartel. Iba al depósito de prensa de Market."

**0:22 a 0:30**

Escena: la caja, entera, en sus manos.

Voz: "Quería soltar ese papel antes de que tres ejércitos lo convirtieran en una condena. Rota, la copia no servía."

**0:30 a 0:38**

Escena: la puerta del depósito, con el ruido de las rotativas detrás.

Voz: "Tenía que llegar entera."

### market. Cierre

Archivo `a0_market_out`. Dura 0:38.

**0:00 a 0:08**

Escena: la copia, sobre una mesa de imprenta, entre resmas.

Voz: "La copia llegó."

**0:08 a 0:20**

Escena: esa misma tarde, otra rotativa imprime un parte oficial. Los diarios salen calientes.

Voz: "Esa tarde las capitales publicaron la versión que iban a repetir durante años: Land Act había sido una operación encubierta de una coalición rival. Cualquier relato sobre un grupo sin bandera era desinformación de guerra."

**0:20 a 0:30**

Escena: las dos hojas, la copia y el recorte del parte, una al lado de la otra.

Voz: "Ese día quedaron dos páginas. Una nombraba a Cero y explicaba por qué hacía falta la guerra. La otra acusaba a una coalición."

**0:30 a 0:38**

Escena: el recorte oficial cae sobre la copia y la tapa.

Voz: "No hizo falta quemar la nota. Alcanzó con que nadie la abriera. El mundo se quedó con el parte."

### fortcarson. Entrada

Archivo `a0_fortcarson_in`. Dura 0:42. Clima: nublado, al anochecer.

Rótulo: DÍA 8. ANOCHECER. FORT CARSON.

**0:00 a 0:10**

Escena: tres cuarteles que se vacían a la vez. Portones abiertos, motores, polvo.

Voz: "Al anochecer, la OTAN, la FSMP y la OSN ya habían salido de sus cuarteles. Cada una seguía convencida de que le habían disparado primero."

**0:10 a 0:22**

Escena: Fort Carson, entero, con la luz del atardecer sobre las paredes.

Voz: "En los años que vienen, Fort Carson va a figurar entre los lugares devastados. Esa noche todavía estaba en pie."

**0:22 a 0:32**

Escena: la entrada del fuerte, el portón, el camino. No hay una caja. No hay un papel.

Voz: "Ya no quedaba nada que encontrar. No había otra prueba. Solo la entrada, y quién cruzaba primero."

**0:32 a 0:42**

Escena: tres grupos se acercan a la entrada. Sus insignias no se leen.

Voz: "No había que arrasarlo. Había que tenerlo. Esa entrada iba a ser el primer combate con nombre de la guerra que volvía."

### fortcarson. Cierre

Archivo `a0_fortcarson_out`. Dura 0:40.

**0:00 a 0:10**

Escena: la entrada tomada. El fuerte sigue entero atrás, con humo a lo lejos.

Voz: "Quien sostuvo la entrada cruzó primero."

**0:10 a 0:24**

Escena: un montaje lento, sin ruido de guerra. La cinta de K-4. El cuarto de compuertas. El sello viejo. La credencial sin nombre. La chapa del lote. La página de Cero. La nota de la casa.

Voz: "La cinta. Las compuertas. El técnico. El sello viejo. El lote civil. La página firmada por Cero. La nota de la casa. Todo existía. Todo quedó en algún cajón."

**0:24 a 0:32**

Escena: el recorte oficial, encima de todo.

Voz: "Pero el parte decía otra cosa. Y el parte fue lo que quedó."

**0:32 a 0:40**

Escena: plano abierto de Fort Carson, de noche.

Rótulo: FIN DEL ACTO 0.

Voz: "San Andreas volvió a la guerra. Cuánto iba a durar, y cómo iba a terminar, es otra historia."
