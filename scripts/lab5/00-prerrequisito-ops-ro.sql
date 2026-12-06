-- scripts/lab5/00-prerrequisito-ops-ro.sql — prerrequisito del Lab 5: C##OPS_RO debe poder leer el alert log
-- El runbook de salud (15-healthcheck.sql) y la verificación final (16) consultan v$diag_alert_ext con la cuenta
-- de solo lectura. SELECT_CATALOG_ROLE no incluye esa vista: hace falta un GRANT explícito, común a todos los contenedores.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>. Es idempotente.
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 120 PAGESIZE 50 FEEDBACK OFF
COLUMN grantee FORMAT A12
COLUMN table_name FORMAT A20
COLUMN privilege FORMAT A10
PROMPT ===== Privilegios de objeto de C##OPS_RO antes =====
SELECT grantee, table_name, privilege, common FROM dba_tab_privs WHERE grantee = 'C##OPS_RO';
GRANT SELECT ON sys.v_$diag_alert_ext TO c##ops_ro CONTAINER = ALL;
PROMPT ===== Después: lectura del alert log concedida (solo SELECT, sigue siendo una cuenta de solo lectura) =====
SELECT grantee, table_name, privilege, common FROM dba_tab_privs WHERE grantee = 'C##OPS_RO';
EXIT
