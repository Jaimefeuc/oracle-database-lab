-- scripts/lab5/10-reto-redo.sql — reto de la Parte K: cuántos cambios de log provocó la carga de TiendaSur
-- Solo lee. Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 160 PAGESIZE 100 FEEDBACK OFF
COLUMN hora FORMAT A16
PROMPT ===== 1. Cambios de log por hora (últimas 24 h) =====
SELECT TO_CHAR(first_time, 'YYYY-MM-DD HH24') AS hora, COUNT(*) AS cambios_de_log
  FROM v$log_history WHERE first_time > SYSDATE - 1
 GROUP BY TO_CHAR(first_time, 'YYYY-MM-DD HH24') ORDER BY 1;
PROMPT ===== 2. Tamaño actual de los grupos =====
SELECT group#, ROUND(bytes / 1048576) AS mb, members, status FROM v$log ORDER BY group#;
PROMPT ===== 3. Redo de la hora más cargada (cambios x tamaño de grupo) =====
SELECT h.pico AS cambios_hora_pico, ROUND(h.pico * l.mb) AS mb_redo_aprox
  FROM (SELECT MAX(COUNT(*)) AS pico FROM v$log_history WHERE first_time > SYSDATE - 1
         GROUP BY TO_CHAR(first_time, 'YYYY-MM-DD HH24')) h,
       (SELECT MAX(bytes) / 1048576 AS mb FROM v$log) l;
EXIT
