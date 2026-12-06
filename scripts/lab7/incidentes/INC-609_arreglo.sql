-- INC-609 · arreglo mínimo: retirar el disparador de logon heredado (la PGA automática vuelve sola en cada sesión nueva)
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON
ALTER SESSION SET CONTAINER = FREEPDB1;
DROP TRIGGER t6.trg_sesion_aplicacion;
SELECT COUNT(*) AS disparadores_logon_en_t6 FROM dba_triggers WHERE owner = 'T6' AND triggering_event LIKE 'LOGON%';
EXIT
