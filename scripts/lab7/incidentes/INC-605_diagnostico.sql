-- INC-605 · diagnóstico (PB-3 y RB-2): ¿qué cree el optimizador de CESTA y por qué no se ha actualizado?
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON
ALTER SESSION SET CONTAINER = FREEPDB1;
COLUMN table_name FORMAT A12
COLUMN analizada FORMAT A19
PROMPT == Estadísticas de CESTA frente a las filas reales ==
SELECT table_name, num_rows, TO_CHAR(last_analyzed, 'YYYY-MM-DD HH24:MI:SS') AS analizada, stale_stats, stattype_locked
  FROM dba_tab_statistics WHERE owner = 'T6' AND table_name = 'CESTA' AND object_type = 'TABLE';
SELECT COUNT(*) AS filas_reales FROM t6.cesta;
PROMPT == Cambios desde la última recogida ==
EXEC DBMS_STATS.FLUSH_DATABASE_MONITORING_INFO
SELECT inserts, updates, deletes FROM dba_tab_modifications WHERE table_owner = 'T6' AND table_name = 'CESTA';
PROMPT == Una recogida normal (lo que haría la tarea automática o el proceso de carga) ==
EXEC DBMS_STATS.GATHER_TABLE_STATS('T6', 'CESTA')
EXIT
