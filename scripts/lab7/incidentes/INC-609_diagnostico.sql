-- INC-609 · diagnóstico (PB-4): ¿falta PGA o algo limita la memoria de las sesiones de T6_APP?
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON LONG 2000
ALTER SESSION SET CONTAINER = FREEPDB1;
COLUMN name FORMAT A24
COLUMN value FORMAT A20
COLUMN trigger_name FORMAT A24
COLUMN triggering_event FORMAT A18
COLUMN trigger_body FORMAT A100
COLUMN operation_type FORMAT A16
PROMPT == Parámetros de memoria de la instancia ==
SELECT name, value FROM v$parameter WHERE name IN ('workarea_size_policy', 'pga_aggregate_target', 'sort_area_size', 'hash_area_size');
PROMPT == Áreas de trabajo del informe ejecutado como T6_APP ==
SELECT w.operation_type, w.policy, w.last_execution, w.optimal_executions, w.onepass_executions, w.multipasses_executions,
       ROUND(w.estimated_optimal_size / 1024) AS kb_optimo, ROUND(w.last_memory_used / 1024) AS kb_usados,
       ROUND(w.last_tempseg_size / 1048576, 1) AS mb_temp
  FROM v$sql_workarea w JOIN v$sql s ON s.sql_id = w.sql_id AND s.child_number = w.child_number
 WHERE s.sql_text LIKE 'SELECT /* t6_inc609_informe */%';
PROMPT == Disparadores de inicio de sesión ==
SELECT owner, trigger_name, triggering_event, status FROM dba_triggers WHERE triggering_event LIKE 'LOGON%' AND owner NOT IN ('SYS', 'SYSTEM');
SELECT trigger_body FROM dba_triggers WHERE owner = 'T6' AND triggering_event LIKE 'LOGON%';
EXIT
