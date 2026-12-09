-- Act 0 ODI documents. ASCII only. Run once while a season is active.
-- Winner docs are a0_<id>_ok. Pretext docs are a0_<id>_no. pool stays 0.
-- Images live in ODI_IMAGE_DIR under the same file name.

SET @sid = (SELECT `id` FROM `seasons` WHERE `status` = 'active' ORDER BY `id` DESC LIMIT 1);

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_plataforma_ok', 'intel', 0, 'Cinta de la plataforma', 'RESTRINGIDO', 'Fotograma de la cinta K-4. La cuadrilla no tiene parche.', 80, 0, 10 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_plataforma_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_plataforma_no', 'intel', 0, 'Generadores', 'RESERVADO', 'Los generadores de la plataforma.', 40, 1, 11 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_plataforma_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_convoy_ok', 'intel', 0, 'Cargas internas', 'RESTRINGIDO', 'El convoy llevaba cargas adentro.', 80, 0, 12 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_convoy_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_convoy_no', 'intel', 0, 'Papeles en la boveda', 'RESERVADO', 'Los papeles siguen en el bunker.', 40, 1, 13 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_convoy_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_bunker_ok', 'intel', 0, 'Cajon vacio', 'RESTRINGIDO', 'La pagina ya no esta en el bunker.', 80, 0, 14 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_bunker_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_bunker_no', 'intel', 0, 'Antena', 'RESERVADO', 'Hay que silenciar la antena.', 40, 1, 15 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_bunker_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_antena_ok', 'intel', 0, 'Autenticador FSMP', 'RESTRINGIDO', 'El sello del autenticador es viejo.', 80, 0, 20 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_antena_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_antena_no', 'intel', 0, 'Tecnico', 'RESERVADO', 'El hombre vale vivo o muerto.', 40, 1, 21 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_antena_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_tecnico_ok', 'intel', 0, 'Credenciales falsas', 'RESTRINGIDO', 'Serie corta, sin nombre.', 80, 0, 22 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_tecnico_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_tecnico_no', 'intel', 0, 'Columna de suministros', 'RESERVADO', 'Por la frontera pasa una columna.', 40, 1, 23 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_tecnico_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_frontera_ok', 'intel', 0, 'Ruta vacia', 'RESTRINGIDO', 'No hubo camion en el paso.', 80, 0, 24 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_frontera_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_frontera_no', 'intel', 0, 'Deposito', 'RESERVADO', 'El galpon de Blueberry es municion.', 40, 1, 25 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_frontera_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_blueberry_ok', 'intel', 0, 'Patente del lote', 'RESTRINGIDO', 'La serie del lote es la de Land Act.', 80, 0, 30 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_blueberry_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_blueberry_no', 'intel', 0, 'Bote de Easter Basin', 'RESERVADO', 'El bote saca armas o paga.', 40, 1, 31 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_blueberry_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_easter_ok', 'intel', 0, 'Hoja rota', 'RESTRINGIDO', 'Contratista externo. Ref. CERO.', 80, 0, 32 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_easter_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_easter_no', 'intel', 0, 'Columnas cargadas', 'RESERVADO', 'Las columnas del desierto van cargadas.', 40, 1, 33 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_easter_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_carretera_ok', 'intel', 0, 'Camiones vacios', 'RESTRINGIDO', 'Los camiones van vacios. La nota tiene la direccion de la casa. Direccion pendiente.', 80, 0, 34 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_carretera_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_carretera_no', 'intel', 0, 'Casa', 'RESERVADO', 'En la casa hay armas y plata. Direccion pendiente.', 40, 1, 35 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_carretera_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_casa_ok', 'intel', 0, 'Memo', 'RESTRINGIDO', 'La nota explica la presa, los tres tonos y las credenciales.', 80, 0, 40 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_casa_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_casa_no', 'intel', 0, 'Parte de Market', 'RESERVADO', 'Los papeles de Market son un parte para publicar o destruir.', 40, 1, 41 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_casa_no');

INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_market_ok', 'intel', 0, 'La copia', 'RESTRINGIDO', 'La copia y el recorte con la mentira oficial.', 80, 0, 42 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_market_ok');
INSERT INTO `odi_documents` (`season_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `is_fake`, `sort_order`)
SELECT @sid, 'a0_market_no', 'intel', 0, 'Columna de Fort Carson', 'RESERVADO', 'Hay que pegarle a la columna antes de que salga.', 40, 1, 43 FROM `seasons` s WHERE s.`id` = @sid AND NOT EXISTS (SELECT 1 FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_market_no');

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Fotograma', 'La cuadrilla de la cinta no tiene parche. El archivo viaja en el ultimo camion del convoy de generadores.', 'a0_plataforma_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_plataforma_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'La columna que sale del puerto es la energia de la plataforma.', 'a0_plataforma_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_plataforma_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Fotograma', 'Las cargas estaban adentro del camion. La pagina ya no esta en el bunker de la presa. Hay que sostenerlo.', 'a0_convoy_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_convoy_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Escaneo', 'Los papeles siguen en la boveda del bunker.', 'a0_convoy_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_convoy_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'El cajon esta vacio. La antena al norte de Las Venturas tiene el registro. Hay que sacarlo, no callar la antena.', 'a0_bunker_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_bunker_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Hay que silenciar la antena al norte de Las Venturas.', 'a0_bunker_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_bunker_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Autenticador viejo de la FSMP. El tecnico tiene que llegar vivo a Palomino.', 'a0_antena_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_antena_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'El tecnico vale vivo o muerto.', 'a0_antena_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_antena_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Credenciales falsas, serie corta, sin el nombre. En Bayside no hay camion. Hay que sostener el paso.', 'a0_tecnico_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_tecnico_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Por Bayside pasa una columna de suministros.', 'a0_tecnico_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_tecnico_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'La ruta quedo vacia. El galpon de Blueberry guarda la chapa del lote. El pueblo no se quema.', 'a0_frontera_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_frontera_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'El galpon de Blueberry es un deposito de municion.', 'a0_frontera_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_frontera_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Patente del lote. En Easter Basin la caja es una pagina. El bote no se hunde.', 'a0_blueberry_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_blueberry_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'El bote de Easter Basin saca armas o paga.', 'a0_blueberry_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_blueberry_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Escaneo', 'Hoja rota. Contratista externo, ref. CERO. En Bone County no hay carga que robar.', 'a0_easter_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_easter_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Las columnas del desierto van cargadas.', 'a0_easter_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_easter_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Camiones vacios y la nota con la direccion de la casa. Adentro hay una nota. Direccion pendiente.', 'a0_carretera_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_carretera_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'La casa es armas y plata. Direccion pendiente.', 'a0_carretera_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_carretera_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'El memo. En Market la copia no se rompe.', 'a0_casa_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_casa_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Los papeles de Market son un parte de la coalicion para publicar o destruir.', 'a0_casa_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_casa_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'La copia y el recorte. Fort Carson no se arrasa. Se sostiene la entrada.', 'a0_market_ok.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_market_ok' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`)
SELECT d.`id`, 1, 'Foto', 'Hay que pegarle a la columna de la OTAN en Fort Carson antes de que salga.', 'a0_market_no.png' FROM `odi_documents` d WHERE d.`season_id` = @sid AND d.`code` = 'a0_market_no' AND NOT EXISTS (SELECT 1 FROM `odi_fragments` f WHERE f.`document_id` = d.`id`);
