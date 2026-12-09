-- Test season for the season / ODI system. Placeholder content, safe to re-run.
-- Usage (Docker MySQL):
--   docker exec -i <mysql_container> mysql -uroot -padmin wz_db < server/scriptfiles/season/seed_test.sql
-- Then in game: /ttemporadas, /tiniciar <id>, /odi, /tevento signal, /tresolver <clanid> PUERTO, /tcerrar.
-- Keep text ASCII only (no accents): CEF chunks are split by bytes.

SET @season_name = 'Temporada de prueba';

-- cleanup of a previous run (only if it never left draft)
SET @old_id = (SELECT `id` FROM `seasons` WHERE `name` = @season_name AND `status` = 'draft' LIMIT 1);
DELETE f FROM `odi_fragments` f JOIN `odi_documents` d ON d.`id` = f.`document_id` WHERE d.`season_id` = @old_id;
DELETE a FROM `odi_access` a JOIN `odi_documents` d ON d.`id` = a.`document_id` WHERE d.`season_id` = @old_id;
DELETE FROM `odi_documents` WHERE `season_id` = @old_id;
DELETE s FROM `season_cinematic_steps` s JOIN `season_cinematics` c ON c.`id` = s.`cinematic_id` WHERE c.`season_id` = @old_id;
DELETE FROM `season_cinematics` WHERE `season_id` = @old_id;
DELETE b FROM `season_branches` b JOIN `season_chapters` c ON c.`id` = b.`chapter_id` WHERE c.`season_id` = @old_id;
DELETE FROM `season_chapters` WHERE `season_id` = @old_id;
DELETE FROM `seasons` WHERE `id` = @old_id;

-- season
INSERT INTO `seasons` (`name`, `starts_at`, `ends_at`, `status`)
VALUES (@season_name, NOW(), NOW() + INTERVAL 30 DAY, 'draft');
SET @season = LAST_INSERT_ID();

-- chapters
INSERT INTO `season_chapters` (`season_id`, `sort_order`, `title`) VALUES (@season, 1, 'El muelle');
SET @ch1 = LAST_INSERT_ID();
INSERT INTO `season_chapters` (`season_id`, `sort_order`, `title`) VALUES (@season, 2, 'La pista');
SET @ch2 = LAST_INSERT_ID();

-- branches: NULL required_outcome = default branch
INSERT INTO `season_branches` (`chapter_id`, `code`, `required_outcome`, `description`) VALUES
  (@ch1, 'muelle', NULL, 'Disputa por el control del puerto'),
  (@ch2, 'pista_sitiada', NULL, 'El aeropuerto sigue en manos neutrales'),
  (@ch2, 'pista_tomada', 'PUERTO', 'El clan que tomo el puerto llega con ventaja al aeropuerto');

-- initial lore: public for everyone once the season leaves draft
INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `title`, `classification`, `body`, `reliability`, `sort_order`) VALUES
  (@season, NULL, 'LORE-001', 'lore', 'Informe de situacion inicial', 'PUBLICO',
   'A todas las unidades:\n\nTexto de ejemplo del informe inicial. Aqui va el contexto general de la temporada: que paso, quien controla que zona y por que los clanes se disputan el puerto.\n\nOrigen del primer reporte: [[OPERADOR KESTREL]], sector [[PUERTO ESTE]].',
   92, 1),
  (@season, NULL, 'LORE-002', 'lore', 'Cronologia', 'RESTRINGIDO',
   'DIA 0  - texto de ejemplo.\nDIA 3  - texto de ejemplo.\nDIA 9  - texto de ejemplo con un dato [[REDACTADO]].\nDIA 12 - texto de ejemplo.\n\nNota del archivista: una de estas fechas no coincide con otros registros.',
   74, 2),
  (@season, NULL, 'LORE-003', 'lore', 'Directiva para operadores', 'PUBLICO',
   '1. Cada documento lleva tu marca de operador.\n2. Los fragmentos sellados se liberan cuando tu clan consigue la informacion en el terreno.\n3. La fiabilidad indica que tan verificada esta una fuente. No es una garantia.',
   100, 3);

-- intel: locked until a clan earns access (/todiacceso <clanid> <docid> [fragmento])
INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `title`, `classification`, `body`, `reliability`, `is_fake`, `public_at`, `sort_order`) VALUES
  (@season, @ch1, 'INT-101', 'intel', 'Interceptacion: frecuencia del puerto', 'SECRETO',
   'Resumen de ejemplo del documento de inteligencia. Este texto solo se ve con acceso completo.',
   58, 0, NOW() + INTERVAL 7 DAY, 10);
SET @intel = LAST_INSERT_ID();

INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`, `image`) VALUES
  (@intel, 1, 'Transcripcion parcial', '...el cargamento sale a las [[0400]] desde el muelle [[7]]. Texto de ejemplo del primer fragmento.', NULL),
  (@intel, 2, 'Registro de carga', 'Contenedores 7A a 7F. Peso declarado: [[REDACTADO]]. Texto de ejemplo del segundo fragmento.', NULL),
  (@intel, 3, 'Fotografia aerea', 'Texto de ejemplo del tercer fragmento. La imagen se sirve desde la web-app con un token de un solo uso.', 'int101_aerea.png');

-- event pool: hourly events grant the next locked fragment (or the whole doc) of these documents.
-- Antennas prefer transmissions; trucks and HVTs prefer minor intel.
INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `sort_order`) VALUES
  (@season, NULL, 'TX-001', 'transmission', 1, 'Transmision interceptada: frecuencia 141.7', 'SECRETO',
   '[CAPTURA 03:12:44] ...portadora debil...\n\nVOZ 1: el convoy no paso por el puente.\nVOZ 2: entonces alguien les aviso. Cambien la ruta a [[RUTA 2]].\nVOZ 1: y el paquete?\nVOZ 2: lo tiene [[CUERVO]]. Fin de la transmision.',
   66, 20);
INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `sort_order`) VALUES
  (@season, NULL, 'TX-002', 'transmission', 1, 'Transmision interceptada: canal militar', 'ALTO SECRETO',
   'Texto de ejemplo. Solo se ve completo cuando el clan reune todos los fragmentos.',
   48, 21);
SET @tx2 = LAST_INSERT_ID();
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`) VALUES
  (@tx2, 1, 'Primer segmento', '...todas las unidades al punto [[ECO]]. Texto de ejemplo del primer segmento.'),
  (@tx2, 2, 'Segundo segmento', 'La orden viene firmada por [[REDACTADO]]. Texto de ejemplo del segundo segmento.');

INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `sort_order`) VALUES
  (@season, NULL, 'INT-201', 'intel', 1, 'Manifiesto de carga recuperado', 'RESTRINGIDO',
   'Texto de ejemplo del manifiesto. Lista de contenedores y destinos.',
   80, 30);
SET @int201 = LAST_INSERT_ID();
INSERT INTO `odi_fragments` (`document_id`, `sort_order`, `title`, `body`) VALUES
  (@int201, 1, 'Pagina 1', 'Contenedores 12 a 18 con destino [[DESCONOCIDO]]. Texto de ejemplo.'),
  (@int201, 2, 'Pagina 2', 'Firma del responsable: [[C.]]. Texto de ejemplo.');
INSERT INTO `odi_documents` (`season_id`, `chapter_id`, `code`, `category`, `pool`, `title`, `classification`, `body`, `reliability`, `sort_order`) VALUES
  (@season, NULL, 'INT-202', 'intel', 1, 'Interrogatorio de un objetivo', 'SECRETO',
   'El objetivo afirma que trabaja para [[CUERVO]] desde el DIA 3. Texto de ejemplo del interrogatorio.',
   41, 31);

-- event spots (approximate coordinates, re-record them in game with /teventopos and /teventodest).
-- boundary_id: 0 Los Santos, 1 San Fierro, 2 Las Venturas, 3 Red County, 4 Tierra Robada.
DELETE FROM `season_event_spots` WHERE `name` LIKE '%(prueba)';
INSERT INTO `season_event_spots` (`type`, `boundary_id`, `name`, `x`, `y`, `z`, `a`, `dest_x`, `dest_y`, `dest_z`) VALUES
  ('signal', 0, 'Antena de Vinewood (prueba)', 1410.0, -805.0, 85.0, 0.0, NULL, NULL, NULL),
  ('truck', 0, 'Muelles de Ocean Docks (prueba)', 2770.0, -2420.0, 13.6, 90.0, 1900.0, -2350.0, 13.5),
  ('hvt', 0, 'Grove Street (prueba)', 2495.0, -1685.0, 13.5, 0.0, NULL, NULL, NULL),
  ('signal', 1, 'Antena de Missionary Hill (prueba)', -2530.0, -640.0, 147.9, 0.0, NULL, NULL, NULL),
  ('truck', 1, 'Easter Basin (prueba)', -1700.0, 20.0, 3.5, 0.0, -1400.0, -250.0, 14.1),
  ('hvt', 1, 'Doherty (prueba)', -2030.0, 170.0, 28.8, 0.0, NULL, NULL, NULL),
  ('signal', 2, 'Antena de Prickle Pine (prueba)', 1450.0, 2800.0, 10.8, 0.0, NULL, NULL, NULL),
  ('truck', 2, 'Aeropuerto de Las Venturas (prueba)', 1580.0, 1280.0, 10.8, 0.0, 2150.0, 1000.0, 10.8),
  ('hvt', 2, 'Redsands East (prueba)', 1810.0, 2050.0, 10.8, 0.0, NULL, NULL, NULL),
  ('signal', 3, 'Antena de Montgomery (prueba)', 1300.0, 250.0, 19.5, 0.0, NULL, NULL, NULL),
  ('truck', 3, 'Blueberry (prueba)', 230.0, -150.0, 1.6, 0.0, 2300.0, 20.0, 26.5),
  ('hvt', 3, 'Dillimore (prueba)', 660.0, -560.0, 16.3, 0.0, NULL, NULL, NULL),
  ('signal', 4, 'Antena de Bayside (prueba)', -2500.0, 2350.0, 4.9, 0.0, NULL, NULL, NULL),
  ('truck', 4, 'El Quebrados (prueba)', -1500.0, 2600.0, 55.8, 0.0, -800.0, 1500.0, 22.0),
  ('hvt', 4, 'Presa Sherman (prueba)', -900.0, 2000.0, 60.9, 0.0, NULL, NULL, NULL);

-- cinematics: cap<order>_intro plays when a chapter starts, cap<order>_<OUTCOME> when it is resolved
INSERT INTO `season_cinematics` (`season_id`, `code`, `title`) VALUES (@season, 'cap1_intro', 'El muelle');
SET @cine = LAST_INSERT_ID();
INSERT INTO `season_cinematic_steps`
  (`cinematic_id`, `step_order`, `from_x`, `from_y`, `from_z`, `to_x`, `to_y`, `to_z`,
   `look_from_x`, `look_from_y`, `look_from_z`, `look_to_x`, `look_to_y`, `look_to_z`, `duration_ms`, `subtitle`) VALUES
  (@cine, 1, 2860.0, -2620.0, 70.0, 2620.0, -2360.0, 45.0, 2750.0, -2450.0, 15.0, 2650.0, -2400.0, 15.0, 6000,
   'El puerto quedo sin dueno. Quien lo controle, controla el suministro.'),
  (@cine, 2, 2450.0, -2300.0, 85.0, 2300.0, -2200.0, 70.0, 2200.0, -2000.0, 30.0, 1600.0, -1400.0, 60.0, 5500,
   'Capitulo 1: El muelle.');

INSERT INTO `season_cinematics` (`season_id`, `code`, `title`) VALUES (@season, 'cap1_PUERTO', 'El puerto cae');
SET @cine = LAST_INSERT_ID();
INSERT INTO `season_cinematic_steps`
  (`cinematic_id`, `step_order`, `from_x`, `from_y`, `from_z`, `to_x`, `to_y`, `to_z`,
   `look_from_x`, `look_from_y`, `look_from_z`, `look_to_x`, `look_to_y`, `look_to_z`, `duration_ms`, `subtitle`) VALUES
  (@cine, 1, 2700.0, -2500.0, 40.0, 2760.0, -2420.0, 25.0, 2720.0, -2400.0, 14.0, 2740.0, -2380.0, 14.0, 6000,
   'El puerto tiene nuevo dueno. La ruta hacia el aeropuerto queda abierta.');

INSERT INTO `season_cinematics` (`season_id`, `code`, `title`) VALUES (@season, 'cap2_intro', 'La pista');
SET @cine = LAST_INSERT_ID();
INSERT INTO `season_cinematic_steps`
  (`cinematic_id`, `step_order`, `from_x`, `from_y`, `from_z`, `to_x`, `to_y`, `to_z`,
   `look_from_x`, `look_from_y`, `look_from_z`, `look_to_x`, `look_to_y`, `look_to_z`, `duration_ms`, `subtitle`) VALUES
  (@cine, 1, 1500.0, -2700.0, 60.0, 1900.0, -2650.0, 50.0, 1650.0, -2500.0, 13.0, 1750.0, -2450.0, 13.0, 6500,
   'Capitulo 2: La pista. El aeropuerto es el ultimo punto de salida.');

SELECT @season AS season_id, @ch1 AS chapter1_id, @ch2 AS chapter2_id, @intel AS intel_doc_id;
