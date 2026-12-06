# Runbook: pérdida de un datafile de aplicación (Oracle 26ai Free, contenedor `oralab-26ai`)

**Cuándo usarlo:** una consulta o un proceso de fondo falla porque falta o no se puede leer un datafile de un tablespace de aplicación (no SYSTEM ni UNDO de la raíz). Probado en el simulacro D del Lab 5 (`scripts/lab5/14d-perdida-datafile.sh`).

## 1. Síntoma

- En la sesión: `ORA-01116: error in opening database file n`, `ORA-01110: data file n: '<ruta>'` y `ORA-27041: unable to open file` (con `Linux-x86_64 Error: 2: No such file or directory`).
- En el alert log: los mismos tres errores. Si aparece **`ORA-63999: data file suffered media failure`**, Oracle ha cerrado la PDB entera para protegerla (desde 21c).

```bash
docker exec oralab-26ai bash -c 'tail -200 /opt/oracle/diag/rdbms/free/FREE/trace/alert_FREE.log | grep -E "ORA-0111[0-9]|ORA-27041|ORA-63999"'
```

## 2. Comprobaciones previas (no tocar nada hasta tener las tres respuestas)

```sql
-- como SYSDBA en CDB$ROOT
SELECT log_mode FROM v$database;                         -- ¿ARCHIVELOG? Si es NOARCHIVELOG, PARAR y escalar (ver 5)
SELECT name, open_mode FROM v$pdbs;                      -- ¿la PDB sigue READ WRITE o está MOUNTED?
SELECT file#, name FROM v$datafile WHERE file# = &n;     -- número y ruta del archivo
```

```bash
docker exec -i oralab-26ai rman target / <<< "LIST BACKUP OF DATAFILE n;"   # ¿hay copia? Si no hay, PARAR y escalar
```

## 3. Reparación (elige el camino según el estado de la PDB)

**Camino A: la PDB sigue abierta (READ WRITE).** Solo el tablespace afectado está fuera de servicio:

```sql
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER DATABASE DATAFILE n OFFLINE;
```
```
RMAN> RESTORE DATAFILE n;
RMAN> RECOVER DATAFILE n;
```
```sql
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER DATABASE DATAFILE n ONLINE;
```

**Camino B: Oracle cerró la PDB (MOUNTED, ORA-63999).** Esperar a que quede completamente `MOUNTED` (no lanzar RMAN durante el cierre), y entonces:

```
RMAN> RESTORE DATAFILE n;
RMAN> RECOVER DATAFILE n;
```
```sql
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER DATABASE DATAFILE n ONLINE;
ALTER SESSION SET CONTAINER = CDB$ROOT;
ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;
```

La CDB y el resto de PDB siguen en servicio en los dos caminos. No hace falta `RESETLOGS`: es una recuperación completa.

## 4. Verificación

```sql
SELECT name, open_mode FROM v$pdbs;                              -- FREEPDB1 READ WRITE
SELECT file#, status FROM v$datafile WHERE file# = &n;           -- ONLINE
SELECT * FROM v$recover_file;                                    -- sin filas
ALTER SESSION SET CONTAINER = FREEPDB1;
SELECT estudiante_id, estado FROM admin_academia.aca_estudiantes WHERE estudiante_id = 104;  -- fila de control
```

Ejecutar después el runbook de salud: `bash scripts/ops/ro.sh scripts/lab5/15-healthcheck.sql`.

## 5. A quién avisar

- **Antes de empezar:** al responsable de la aplicación (el tablespace estará inaccesible; si la PDB se cerró, toda FREEPDB1). Abrir incidencia con hora del primer ORA-.
- **Escalar al DBA responsable** si la base está en NOARCHIVELOG, si no hay copia del archivo, si falta algún archivado que pide `RECOVER`, o si el archivo es de SYSTEM/UNDO de la raíz (eso exige `SHUTDOWN ABORT` → `STARTUP MOUNT` → `RESTORE` → `RECOVER` → `OPEN`).
- **Al terminar:** comunicar RTO (desde el fallo hasta `ONLINE`/`OPEN`) y RPO (0 si `RECOVER` terminó con `media recovery complete`), y hacer una copia RMAN nueva de ese tablespace.
