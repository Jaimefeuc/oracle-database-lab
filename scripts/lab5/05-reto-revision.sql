-- scripts/lab5/05-reto-revision.sql — reto de la Parte F: revisión de código de una consulta del panel de atención al cliente
-- Consulta propuesta: WHERE SUBSTR(telefono, 1, 3) = '600' OR UPPER(apellidos) = 'GIL'
-- Crea los dos índices temporales de la Parte F, mide la consulta rota y la reescrita, y los borra al final.
-- Se ejecuta como SYSDBA: bash scripts/ops/sysdba.sh <este archivo> <evidencia>
WHENEVER SQLERROR EXIT FAILURE
SET LINESIZE 250 PAGESIZE 100 FEEDBACK OFF VERIFY OFF TAB OFF
ALTER SESSION SET CONTAINER = FREEPDB1;
SET SERVEROUTPUT ON FORMAT WRAPPED
BEGIN
  FOR i IN (SELECT index_name FROM dba_indexes WHERE owner = 'TIENDASUR' AND index_name IN ('IX_CLI_TELEFONO', 'IX_CLI_APELLIDOS')) LOOP
    EXECUTE IMMEDIATE 'DROP INDEX tiendasur.' || i.index_name;
  END LOOP;
END;
/
CREATE INDEX tiendasur.ix_cli_telefono ON tiendasur.cliente (telefono);
CREATE INDEX tiendasur.ix_cli_apellidos ON tiendasur.cliente (apellidos);
PROMPT
PROMPT ===== 1. Lo que hay en los datos: apellidos compuestos con mayúscula inicial y teléfonos que empiezan por 6 =====
SELECT (SELECT COUNT(*) FROM tiendasur.cliente WHERE telefono LIKE '600%') AS empiezan_600,
       (SELECT COUNT(*) FROM tiendasur.cliente WHERE UPPER(apellidos) = 'GIL') AS apellidos_igual_gil,
       (SELECT COUNT(*) FROM tiendasur.cliente WHERE apellidos LIKE 'Gil%') AS primer_apellido_gil,
       (SELECT COUNT(*) FROM tiendasur.cliente WHERE apellidos LIKE '% Gil') AS segundo_apellido_gil
  FROM dual;
PROMPT
PROMPT ===== 2. Consulta del PR, tal cual (función sobre las dos columnas y OR) =====
EXEC lab_tools.medir.consulta('PR tal cual', q'[SELECT * FROM tiendasur.cliente WHERE SUBSTR(telefono, 1, 3) = '600' OR UPPER(apellidos) = 'GIL']')
PROMPT
PROMPT ===== 3. Reescrita: columnas desnudas (LIKE con prefijo, igualdad con el dato tal como se guarda) y OR como UNION ALL =====
EXEC lab_tools.medir.consulta('reescrita (OR en el WHERE)', q'[SELECT * FROM tiendasur.cliente WHERE telefono LIKE '600%' OR apellidos = 'Gil']')
EXEC lab_tools.medir.consulta('reescrita (UNION ALL)', q'[SELECT * FROM tiendasur.cliente WHERE telefono LIKE '600%' UNION ALL SELECT * FROM tiendasur.cliente WHERE apellidos = 'Gil' AND LNNVL(telefono LIKE '600%')]')
PROMPT
PROMPT ===== 4. Limpieza: los índices temporales se borran (lo que se quiera conservar entra por migración) =====
DROP INDEX tiendasur.ix_cli_telefono;
DROP INDEX tiendasur.ix_cli_apellidos;
SELECT COUNT(*) AS indices_cliente FROM dba_indexes WHERE owner = 'TIENDASUR' AND table_name = 'CLIENTE';
EXIT
