-- INC-607 · diagnóstico (PB-3 y RB-4): el índice está bien; ¿qué obliga al historial a recorrer la tabla?
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON
ALTER SESSION SET CONTAINER = FREEPDB1;
COLUMN plan_name FORMAT A32
COLUMN origin FORMAT A28
COLUMN sql_plan_baseline FORMAT A32
COLUMN index_name FORMAT A20
PROMPT == El índice de ID_CLIENTE ==
SELECT index_name, status, visibility, TO_CHAR(last_analyzed, 'YYYY-MM-DD HH24:MI') AS analizado
  FROM dba_indexes WHERE owner = 'T6' AND index_name = 'IX_T6_PED_CLIENTE';
PROMPT == Líneas base de SQL Plan Management del historial ==
SELECT sql_handle, plan_name, enabled, accepted, fixed, origin, TO_CHAR(created, 'YYYY-MM-DD HH24:MI') AS creada
  FROM dba_sql_plan_baselines WHERE sql_text LIKE 'SELECT /* t6_inc607_historial */%' ORDER BY created;
PROMPT == Los cursores de la aplicación y la línea base que usan ==
SELECT sql_id, child_number, plan_hash_value, executions, ROUND(buffer_gets / NULLIF(executions, 0)) AS gets_ejec, sql_plan_baseline
  FROM v$sql WHERE sql_text LIKE 'SELECT /* t6_inc607_historial */%' AND parsing_schema_name = 'T6_APP';
EXIT
