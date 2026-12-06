-- scripts/lab5/15-reto-alerta.sql — reto de la Parte P: comprobaciones que solo devuelven filas cuando hay que despertar a alguien
-- (SQLcl · C##OPS_RO · servicio FREE). Sin filas = nada que hacer. Cada fila es una alerta con su motivo.
SET LINESIZE 160 PAGESIZE 100 FEEDBACK ON
COLUMN alerta FORMAT A120
PROMPT ===== Alertas activas (debe salir "no rows selected" en una base sana) =====
SELECT 'FRA al ' || ROUND(100 * space_used / space_limit) || ' % (umbral 85 %): borrar archivados ya copiados o ampliar la FRA' AS alerta
  FROM v$recovery_file_dest WHERE space_limit > 0 AND space_used / space_limit > 0.85
UNION ALL
SELECT 'Ninguna copia RMAN completada en las últimas 24 h'
  FROM dual WHERE NOT EXISTS (SELECT 1 FROM v$rman_backup_job_details WHERE status = 'COMPLETED' AND end_time > SYSDATE - 1)
UNION ALL
SELECT 'Grupo de redo ' || group# || ' sin archivar y no CURRENT: el archivador está detenido'
  FROM v$log WHERE archived = 'NO' AND status NOT IN ('CURRENT', 'UNUSED')
UNION ALL
SELECT 'ORA-01555 (snapshot too old) en las últimas 24 h: ' || SUM(ssolderrcnt) || ' consultas fallaron por falta de undo'
  FROM v$undostat WHERE begin_time > SYSDATE - 1 HAVING SUM(ssolderrcnt) > 0;
EXIT
