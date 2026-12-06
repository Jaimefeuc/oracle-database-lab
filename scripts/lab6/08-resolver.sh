#!/usr/bin/env bash
# scripts/lab6/08-resolver.sh — pasos 4 a 6 del método para cada incidente de la guardia (Lab 6, Parte I)
#   sintoma N     reproduce el síntoma por el camino del consumidor (la aplicación entra por academia_app)
#   intervenir N  aplica la intervención más pequeña, mostrando antes la sentencia exacta
#   validar N     comprueba el resultado con el mismo instrumento con el que se vio el síntoma
# Uso: bash scripts/lab6/08-resolver.sh sintoma|intervenir|validar 1|2|3 | tee "$EVID_LAB6/script/$(ts)_08-....script.log"
set -uo pipefail
source scripts/deployment/env/00-config.sh
source scripts/ops/cabecera.sh "08-resolver-${1:-}-inc${2:-}" || exit 2
sql() { docker exec -i -e NLS_LANG=AMERICAN_AMERICA.AL32UTF8 "$CONT_NAME" sqlplus -s -L / as sysdba; }
consumidor() {
  echo "-- La aplicación intenta entrar por academia_app (bash scripts/ops/app.sh scripts/lab6/08-validar-app.sql):"
  bash scripts/ops/app.sh scripts/lab6/08-validar-app.sql 2>&1 | grep -vE '^\s*$' | awk 'NR<=12' || true
}
listener() {
  echo "-- Lo que anuncia el listener (lsnrctl status):"
  docker exec "$CONT_NAME" lsnrctl status | awk '/^Service "(academia_app|freepdb1)"/ {print; getline; print}'
}
case "${1:-} ${2:-}" in
  "sintoma 2") consumidor; listener ;;
  "sintoma 3") consumidor ;;
  "intervenir 1")
    BLOQ=$(printf "SET HEADING OFF FEEDBACK OFF PAGESIZE 0\nSELECT s.sid || ',' || s.serial# FROM v\$session s WHERE s.sid IN (SELECT blocking_session FROM v\$session WHERE blocking_session IS NOT NULL) AND s.username = 'APP_ACADEMIA' AND ROWNUM = 1;\nEXIT\n" | sql | xargs)
    [ -n "$BLOQ" ] || { echo "No hay ninguna sesión de APP_ACADEMIA bloqueando: nada que terminar"; exit 1; }
    echo "Bloqueador confirmado en el diagnóstico: sesión $BLOQ de APP_ACADEMIA (módulo matriculas, dormida en PL/SQL lock timer)."
    echo "Sentencia: ALTER SYSTEM KILL SESSION '$BLOQ' IMMEDIATE;"
    printf "SET FEEDBACK ON\nALTER SYSTEM KILL SESSION '%s' IMMEDIATE;\nEXIT\n" "$BLOQ" | sql
    sleep 5 ;;
  "intervenir 2")
    echo "Sentencias: (en FREEPDB1) EXEC DBMS_SERVICE.START_SERVICE('academia_app'); ALTER PLUGGABLE DATABASE FREEPDB1 SAVE STATE;"
    sql <<'SQL'
SET FEEDBACK ON
ALTER SESSION SET CONTAINER = FREEPDB1;
EXEC DBMS_SERVICE.START_SERVICE('academia_app')
ALTER PLUGGABLE DATABASE FREEPDB1 SAVE STATE;
SQL
    ;;
  "intervenir 3")
    echo "Sentencia: (en FREEPDB1) ALTER USER app_academia ACCOUNT UNLOCK;"
    printf "SET FEEDBACK ON\nALTER SESSION SET CONTAINER = FREEPDB1;\nALTER USER app_academia ACCOUNT UNLOCK;\nEXIT\n" | sql ;;
  "validar 1")
    sql <<'SQL'
SET LINESIZE 120 PAGESIZE 50 FEEDBACK OFF
COLUMN username FORMAT A13
SELECT COUNT(*) AS sesiones_bloqueadas FROM v$session WHERE blocking_session IS NOT NULL;
SELECT username, COUNT(*) AS sesiones FROM v$session WHERE username IN ('APP_ACADEMIA', 'ANA_GARCIA') GROUP BY username;
ALTER SESSION SET CONTAINER = FREEPDB1;
SELECT estudiante_id, estado FROM admin_academia.aca_estudiantes WHERE estudiante_id = 101;
SQL
    ;;
  "validar 2")
    listener; consumidor
    sql <<'SQL'
SET LINESIZE 120 PAGESIZE 50 FEEDBACK OFF
COLUMN name FORMAT A16
COLUMN state FORMAT A8
SELECT con_name, state FROM dba_pdb_saved_states WHERE con_name = 'FREEPDB1';
SELECT name, con_id FROM v$active_services WHERE name = 'academia_app';
SQL
    ;;
  "validar 3")
    sql <<'SQL'
SET LINESIZE 120 PAGESIZE 50 FEEDBACK OFF
COLUMN username FORMAT A13
COLUMN account_status FORMAT A16
ALTER SESSION SET CONTAINER = FREEPDB1;
SELECT username, account_status, profile FROM dba_users WHERE username = 'APP_ACADEMIA';
SQL
    consumidor ;;
  *) echo "Uso: $0 sintoma 2|3 | intervenir 1|2|3 | validar 1|2|3" >&2; exit 2 ;;
esac
