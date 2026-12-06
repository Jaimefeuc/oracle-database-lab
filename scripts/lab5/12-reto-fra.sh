#!/usr/bin/env bash
# scripts/lab5/12-reto-fra.sh — reto de la Parte M: el coste de un DELETE (y del resto del script 12) en la FRA
# Anota el espacio usado de la FRA, repite 12-undo-y-redo.sql, archiva el log actual y vuelve a medir.
# Uso: bash scripts/lab5/12-reto-fra.sh
set -euo pipefail
source scripts/deployment/env/00-config.sh
sql() { docker exec -i "$CONT_NAME" sqlplus -s -L / as sysdba; }
usado() { printf "SET HEADING OFF FEEDBACK OFF PAGESIZE 0\nALTER SYSTEM ARCHIVE LOG CURRENT;\nSELECT space_used FROM v\$recovery_file_dest;\nEXIT\n" | sql | tr -dc '0-9'; }
A=$(usado)
echo "FRA usada antes (tras archivar el log actual): $A bytes"
bash scripts/ops/sysdba.sh scripts/lab5/12-undo-y-redo.sql | grep -E 'bloques de undo|ROLLBACK'
D=$(usado)
echo "FRA usada después de repetir 12-undo-y-redo.sql y archivar: $D bytes"
echo "Crecimiento de la FRA: $(( (D - A) / 1024 )) KB"
