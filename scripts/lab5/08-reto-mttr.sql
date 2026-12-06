-- scripts/lab5/08-reto-mttr.sql — reto de la Parte I: el MTTR estimado crece con el redo pendiente de aplicar
-- Foto de v$instance_recovery, UPDATE de 20 000 filas (el paso 1 de 13-lgwr-dbwn.sql) SIN checkpoint, y otra foto.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 160 PAGESIZE 100 FEEDBACK OFF
COLUMN momento FORMAT A22
PROMPT ===== Antes (tras un checkpoint para partir de cero) =====
ALTER SYSTEM CHECKPOINT;
SELECT 'antes' AS momento, estimated_mttr, actual_redo_blks, target_redo_blks, recovery_estimated_ios FROM v$instance_recovery;
ALTER SESSION SET CONTAINER = FREEPDB1;
UPDATE admin_academia.aca_estudiantes SET estado = estado;
COMMIT;
ALTER SESSION SET CONTAINER = CDB$ROOT;
PROMPT ===== Después del UPDATE de 20 000 filas, sin checkpoint =====
SELECT 'despues' AS momento, estimated_mttr, actual_redo_blks, target_redo_blks, recovery_estimated_ios FROM v$instance_recovery;
EXIT
