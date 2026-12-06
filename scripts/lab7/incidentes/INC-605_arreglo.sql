-- INC-605 · arreglo mínimo (RB-2): desbloquear, recoger CESTA (solo esa tabla) e invalidar sus cursores
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON
ALTER SESSION SET CONTAINER = FREEPDB1;
COLUMN table_name FORMAT A12
COLUMN analizada FORMAT A19
EXEC DBMS_STATS.UNLOCK_TABLE_STATS('T6', 'CESTA')
EXEC DBMS_STATS.GATHER_TABLE_STATS('T6', 'CESTA', no_invalidate => FALSE)
SELECT table_name, num_rows, TO_CHAR(last_analyzed, 'YYYY-MM-DD HH24:MI:SS') AS analizada, stale_stats, stattype_locked
  FROM dba_tab_statistics WHERE owner = 'T6' AND table_name = 'CESTA' AND object_type = 'TABLE';
SELECT COUNT(*) AS filas_reales FROM t6.cesta;
EXIT
