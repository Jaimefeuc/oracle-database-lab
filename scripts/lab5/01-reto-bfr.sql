-- scripts/lab5/01-reto-bfr.sql — reto de la Parte B: el factor de bloqueo (bfr) contado bloque a bloque
-- Cuenta las filas de cada bloque con DBMS_ROWID (tbs_tiendasur es BIGFILE: el número de bloque se lee en modo 'BIGFILE')
-- y lo compara con NUM_ROWS / BLOCKS del diccionario. Solo lee.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 160 PAGESIZE 100 FEEDBACK OFF
COLUMN tabla FORMAT A8
ALTER SESSION SET CONTAINER = FREEPDB1;
PROMPT
PROMPT ===== 1. Lo que dice el diccionario (estadísticas de V004) =====
SELECT table_name AS tabla, num_rows, blocks, avg_row_len, pct_free, ROUND(num_rows / blocks, 1) AS bfr_medio
  FROM dba_tables WHERE owner = 'TIENDASUR' AND table_name IN ('CLIENTE', 'PEDIDO') ORDER BY 1;
PROMPT
PROMPT ===== 2. Bfr calculado a mano: bytes útiles del bloque (8192 - cabecera ~100) * (1 - PCTFREE) / AVG_ROW_LEN =====
SELECT table_name AS tabla, avg_row_len AS r_bytes,
       FLOOR((8192 - 100) * (1 - pct_free / 100) / avg_row_len) AS bfr_teorico,
       CEIL(num_rows / FLOOR((8192 - 100) * (1 - pct_free / 100) / avg_row_len)) AS bloques_teoricos, blocks AS bloques_medidos
  FROM dba_tables WHERE owner = 'TIENDASUR' AND table_name IN ('CLIENTE', 'PEDIDO') ORDER BY 1;
PROMPT
PROMPT ===== 3. Filas por bloque contadas con DBMS_ROWID.ROWID_BLOCK_NUMBER (mínimo, media y máximo) =====
SELECT 'PEDIDO' AS tabla, COUNT(*) AS bloques_con_filas, MIN(n) AS minimo, ROUND(AVG(n), 1) AS media, MAX(n) AS maximo,
       SUM(n) AS filas
  FROM (SELECT COUNT(*) AS n FROM tiendasur.pedido GROUP BY DBMS_ROWID.ROWID_BLOCK_NUMBER(ROWID, 'BIGFILE'))
UNION ALL
SELECT 'CLIENTE', COUNT(*), MIN(n), ROUND(AVG(n), 1), MAX(n), SUM(n)
  FROM (SELECT COUNT(*) AS n FROM tiendasur.cliente GROUP BY DBMS_ROWID.ROWID_BLOCK_NUMBER(ROWID, 'BIGFILE'));
PROMPT
PROMPT ===== 4. Reparto de PEDIDO: cuántos bloques tienen cada número de filas (los 8 valores más frecuentes) =====
SELECT n AS filas_en_el_bloque, COUNT(*) AS bloques
  FROM (SELECT COUNT(*) AS n FROM tiendasur.pedido GROUP BY DBMS_ROWID.ROWID_BLOCK_NUMBER(ROWID, 'BIGFILE'))
 GROUP BY n ORDER BY COUNT(*) DESC FETCH FIRST 8 ROWS ONLY;
PROMPT
PROMPT ===== 5. Longitud real de las filas de PEDIDO: por qué no caben siempre las mismas =====
SELECT MIN(VSIZE(id_pedido) + VSIZE(id_cliente) + VSIZE(fecha_pedido) + VSIZE(estado) + VSIZE(importe) + VSIZE(canal) + VSIZE(codigo_postal)) AS min_bytes_datos,
       ROUND(AVG(VSIZE(id_pedido) + VSIZE(id_cliente) + VSIZE(fecha_pedido) + VSIZE(estado) + VSIZE(importe) + VSIZE(canal) + VSIZE(codigo_postal)), 1) AS media_bytes_datos,
       MAX(VSIZE(id_pedido) + VSIZE(id_cliente) + VSIZE(fecha_pedido) + VSIZE(estado) + VSIZE(importe) + VSIZE(canal) + VSIZE(codigo_postal)) AS max_bytes_datos
  FROM tiendasur.pedido;
EXIT
