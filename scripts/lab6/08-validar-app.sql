-- scripts/lab6/08-validar-app.sql — prueba por el CAMINO DEL CONSUMIDOR: la aplicación entra por academia_app y lee Academia
-- Uso: bash scripts/ops/app.sh scripts/lab6/08-validar-app.sql   (si no conecta, sale el mismo error que vería la aplicación)
SET TERMOUT OFF
SET SQLFORMAT DEFAULT
SET TERMOUT ON
SET LINESIZE 120 PAGESIZE 50 FEEDBACK OFF
COLUMN usuario FORMAT A14
COLUMN servicio FORMAT A14
COLUMN contenedor FORMAT A10
SELECT SYS_CONTEXT('USERENV', 'SESSION_USER') AS usuario, SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS servicio,
       SYS_CONTEXT('USERENV', 'CON_NAME') AS contenedor,
       (SELECT COUNT(*) FROM admin_academia.aca_estudiantes) AS estudiantes FROM dual;
