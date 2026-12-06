-- INC-607 · arreglo mínimo (RB-4): quitar la línea base FIXED del recorrido completo y que el optimizador vuelva a decidir
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON SERVEROUTPUT ON
ALTER SESSION SET CONTAINER = FREEPDB1;
DECLARE n PLS_INTEGER;
BEGIN
  FOR b IN (SELECT DISTINCT sql_handle FROM dba_sql_plan_baselines
             WHERE sql_text LIKE 'SELECT /* t6_inc607_historial */%' AND fixed = 'YES') LOOP
    n := DBMS_SPM.DROP_SQL_PLAN_BASELINE(sql_handle => b.sql_handle);
    DBMS_OUTPUT.PUT_LINE('Línea base ' || b.sql_handle || ' borrada: ' || n || ' plan(es)');
  END LOOP;
END;
/
ALTER SYSTEM FLUSH SHARED_POOL;
SELECT COUNT(*) AS lineas_base_restantes FROM dba_sql_plan_baselines WHERE sql_text LIKE 'SELECT /* t6_inc607_historial */%';
EXIT
