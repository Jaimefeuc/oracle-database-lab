-- scripts/lab5/02-reto-ux-cli-email.sql — reto de la Parte C: calcula antes de medir (UX_CLI_EMAIL frente a PK_CLIENTE)
-- ANALYZE ... VALIDATE STRUCTURE llena INDEX_STATS (una fila por sesión). Solo lee la estructura.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 170 PAGESIZE 100 FEEDBACK OFF
COLUMN name FORMAT A14
ALTER SESSION SET CONTAINER = FREEPDB1;
PROMPT
PROMPT ===== 1. Cálculo previo: 100 000 entradas, ~30 bytes por entrada de hoja, fo máximo de rama 543 =====
SELECT FLOOR(8000 * 0.9 / 30) AS entradas_por_hoja_estimadas,
       CEIL(100000 / FLOOR(8000 * 0.9 / 30)) AS hojas_estimadas,
       1 + CEIL(LN(CEIL(100000 / FLOOR(8000 * 0.9 / 30))) / LN(543)) AS altura_estimada
  FROM dual;
PROMPT
PROMPT ===== 2. Medida: UX_CLI_EMAIL =====
ANALYZE INDEX tiendasur.ux_cli_email VALIDATE STRUCTURE;
SELECT name, height AS altura, lf_rows AS entradas_hoja, lf_blks AS hojas, br_blks AS ramas,
       ROUND(lf_rows / lf_blks) AS entradas_por_hoja, ROUND(lf_rows_len / lf_rows, 1) AS bytes_por_entrada, pct_used
  FROM index_stats;
PROMPT
PROMPT ===== 3. Medida: PK_CLIENTE (mismo número de entradas) =====
ANALYZE INDEX tiendasur.pk_cliente VALIDATE STRUCTURE;
SELECT name, height AS altura, lf_rows AS entradas_hoja, lf_blks AS hojas, br_blks AS ramas,
       ROUND(lf_rows / lf_blks) AS entradas_por_hoja, ROUND(lf_rows_len / lf_rows, 1) AS bytes_por_entrada, pct_used
  FROM index_stats;
PROMPT
PROMPT ===== 4. Orden de llegada de las claves: el e-mail 'clienteN@...' NO crece con N (orden de texto) =====
SELECT id_cliente, email FROM tiendasur.cliente WHERE id_cliente IN (1, 2, 9, 10, 11, 99, 100, 1000, 99999, 100000) ORDER BY email;
EXIT
