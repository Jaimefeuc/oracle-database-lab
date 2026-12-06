-- scripts/lab5/03-reto-q9.sql — reto de la Parte D: ¿haría cubriente IX_PED_FECHA para Q9?
-- Mide Q9 tal como está (lab_tools.medir.consulta) y compara el tamaño del índice actual con el de la tabla:
-- un índice que cubra SELECT * de PEDIDO tendría que copiar todas sus columnas. Solo lee.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 250 PAGESIZE 100 FEEDBACK OFF VERIFY OFF TAB OFF
COLUMN segment_name FORMAT A14
ALTER SESSION SET CONTAINER = FREEPDB1;
SET SERVEROUTPUT ON FORMAT WRAPPED
PROMPT
PROMPT ===== 1. Q9 con IX_PED_FECHA tal cual =====
EXEC lab_tools.medir.consulta('Q9 últimos 20 (actual)', q'[SELECT * FROM tiendasur.pedido ORDER BY fecha_pedido DESC FETCH FIRST 20 ROWS ONLY]')
PROMPT
PROMPT ===== 2. Tamaño del índice actual frente a la tabla que tendría que copiar para cubrir SELECT * =====
SELECT segment_name, ROUND(bytes / 1048576, 1) AS mb, blocks FROM dba_segments
 WHERE owner = 'TIENDASUR' AND segment_name IN ('PEDIDO', 'IX_PED_FECHA') ORDER BY bytes DESC;
EXIT
