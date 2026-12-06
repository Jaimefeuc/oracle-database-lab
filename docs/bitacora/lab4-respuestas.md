# Lab 4 — Respuestas

Evidencias citadas en `docs/bitacora/lab4/evidencia/` (marca UTC del 06/12/2026).

## Punto de control de la Parte B

En el paso 3 de `20261206T152653Z_00-backup-lab3.script.log` salieron **0 archivos FUERA**: todo aparece como `dentro`, también los cinco datafiles de negocio (`$ORACLE_HOME/dbs/academia01.dbf`…). La razón está en la evidencia 01: en esta versión de la imagen, `$ORACLE_HOME/dbs` es un enlace simbólico a `/opt/oracle/oradata/dbconfig/FREE/dbs`, una carpeta del volumen. Los archivos sobrevivían a `docker rm`, pero estaban en una carpeta que nadie espera y dependían de ese enlace. Por eso los reubiqué igualmente en la Parte C.

## 8.1.1 Respaldo

**1. ¿Por qué la copia de la Parte B es consistente? ¿Qué pasaría con la base abierta?**
`backup-estado.sh` hace `SHUTDOWN IMMEDIATE` antes de copiar (paso 4 de la evidencia 00). Ese cierre hace un checkpoint final: todos los datafiles quedan con el mismo SCN de checkpoint, sin transacciones a medias, y los control files lo registran. Al restaurar, la base abre con `STARTUP` sin aplicar redo. Con la base abierta, cada archivo se copiaría en un instante distinto, mientras DBWn sigue escribiendo, y la copia sería inconsistente. Solo serviría con ARCHIVELOG y una recuperación con redo, que es lo que hace RMAN. Mi base resultó estar en ARCHIVELOG (`log_mode=ARCHIVELOG` en el inventario de la evidencia 00), pero la copia en frío no depende de eso.

**2. ¿Para qué sirven `manifiesto.txt` y `SHA256SUMS`? ¿Qué comprueba `restaurar-estado.sh`?**
El manifiesto dice qué es la copia: etiqueta `lab3-final`, fecha UTC, contenedor, volumen, imagen, commit de Git, tipo (copia en frío consistente) y número de archivos fuera del volumen (0). `SHA256SUMS` guarda la huella de cada archivo. Lo primero que hace `restaurar-estado.sh` es `sha256sum --check`: si un solo archivo no coincide, se detiene sin tocar el volumen. Después pide escribir el nombre del volumen para confirmar.

**3. RPO y RTO con mis datos.**
Mi copia `backups/20261206T152703Z_lab3-final` ocupa **515 MB** comprimida (de un volumen de **4784 MB**). La Parte B completa, con parada, copia y arranque hasta READ WRITE, tardó unos **3 min 20 s** (16:26:53 → 16:30:15 en mi registro).
- **RPO:** perdería todo lo hecho después de las 15:27 UTC del 06/12, el momento de la copia. Por ejemplo, V002 y V003 habría que volver a aplicarlas.
- **RTO:** el tiempo de `restaurar-estado.sh`. No lo he medido todavía (el simulacro es del Lab 5), pero lo estimo en el mismo orden que el backup, unos 3–4 minutos: parar, descomprimir 515 MB y arrancar.

## 8.1.2 Diagnóstico y correcciones

**4. ¿Dónde creó Oracle los datafiles de V000 y por qué? ¿Qué parámetro lo habría evitado?**
En `$ORACLE_HOME/dbs` (`/opt/oracle/product/26ai/dbhomeFree/dbs/academia01.dbf`, etc., bloque 4 de la evidencia 01). V000 usó una ruta relativa (`'academia01.dbf'`) y `db_create_file_dest` estaba vacío (bloque 5: "sin OMF"), así que Oracle resolvió la ruta desde `$ORACLE_HOME/dbs`. Con `DB_CREATE_FILE_DEST=/opt/oracle/oradata`, o simplemente una ruta absoluta, se habrían creado en el volumen, en su carpeta estándar.

**5. ¿Por qué `ALTER TABLESPACE ... RENAME DATAFILE` no basta para mover un archivo?**
Porque solo cambia la ruta que guarda el control file; no copia nada en disco. Por eso `03-reubicar-datafiles.sh` primero pone el tablespace OFFLINE NORMAL, copia el archivo con `cp -p` y después hace RENAME y ONLINE. El ONLINE es el que valida la cabecera del archivo nuevo, y solo entonces se borra el original. El resultado está en `20261206T153015Z_03-reubicar-datafiles.script.log`: los cinco `TBS_*` en `/opt/oracle/oradata/FREE/FREEPDB1/`, con `MAX_MB=1024`. La segunda ejecución responde "Nada que reubicar", lo que demuestra la idempotencia.

**6. ¿Por qué no se edita V000 y se crea V003? ¿Por qué invalidar es mejor que borrar?**
V000 ya se aplicó: una migración aplicada es historia. Si la edito, el repositorio deja de describir lo que se ejecutó, y una base nueva acabaría distinta de las existentes. Las correcciones van hacia delante (*forward-only*). Además, las contraseñas de V000 siguen en el historial de Git aunque las borre del archivo. Lo que protege de verdad es invalidarlas: V003 pasa los `ADMIN_*` a cuentas de solo esquema (`AUTHENTICATION_TYPE = NONE` en `20261206T153045Z_04-V003__...spool.log`). Lo comprobé conectando con la contraseña de V000: `ORA-01017: invalid credential or not authorized`.

**7. ¿Qué demuestra la prueba de persistencia y por qué va después de reubicar?**
Demuestra que la base vive en el volumen y no en el contenedor. En `20261206T153051Z_03-prueba-persistencia.script.log` el contenedor se para, se borra (`docker rm`) y se recrea con el `05` v2 ("El volumen ... ya contiene la base FREE: se reutiliza (sin contraseñas)"). Después salen los mismos cinco tablespaces ONLINE, y `docker port` ya solo muestra `1521/tcp`. Va después de reubicar porque, si los datafiles hubieran estado fuera del volumen, el `docker rm` los habría borrado. Por eso también va después del backup de la Parte B.

## 8.1.3 Instancia y arranque

**8. Tres datos de la instancia y tres de la base de datos.** (`20261206T153150Z_05-instancia-y-base.spool.log`)
- **Instancia:** `HOST_NAME = 7f385314d083`, que cambió respecto a `83525ad30656` de la evidencia 01 porque recreé el contenedor. También la hora de arranque (`ARRANCADA = 2026-12-06 15:31:24`) y el `STATUS = OPEN`. La SGA de 1536 MB y los procesos `db_*_FREE` también son de la instancia.
- **Base de datos:** `DBID = 1518998245` (no cambió al recrear el contenedor), `CREADA = 2026-10-18`, `LOG_MODE = ARCHIVELOG`, y sus archivos: 16 datafiles (3984 MB), 3 tempfiles, 3 miembros de redo y 2 control files.

**9. ¿Qué lee Oracle en NOMOUNT, MOUNT y OPEN? Relación con ORA-01507 y ORA-01219.** (`20261206T153207Z_06-arranque-por-etapas.script.log`)
- **NOMOUNT:** lee el SPFILE, reserva la SGA (Total System Global Area 1603452272 bytes) y arranca los procesos. `v$parameter` responde porque los parámetros ya están en memoria, pero `v$database` da **ORA-01507**: no se ha abierto el control file.
- **MOUNT:** abre los control files (`control01.ctl` y `control02.ctl`). La instancia conoce 16 datafiles y el modo de log, pero `dba_tables` da **ORA-01219**: el diccionario vive en el tablespace SYSTEM, que es un datafile todavía cerrado. Solo funcionan las vistas fijas (V$, X$).
- **OPEN:** abre datafiles y redo online; FREE pasa a READ WRITE.

**10. ¿Por qué FREEPDB1 se abre sola tras `ALTER DATABASE OPEN`? ¿Y si no lo hiciera?**
Porque tiene un estado guardado: `dba_pdb_saved_states` muestra `FREEPDB1  FREE  OPEN` en la evidencia 06, y el alert log registra `ALTER PLUGGABLE DATABASE "FREEPDB1" SAVE STATE`. Si se quedara en MOUNTED, las aplicaciones recibirían ORA-01109. Lo resolvería con `ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;` y, para que no se repita, `ALTER PLUGGABLE DATABASE FREEPDB1 SAVE STATE;`.

**11. ORA-00800 y ORA-20013: ¿alerta real o ruido conocido?**
Ruido conocido. En `20261206T153229Z_06-alert-log.script.log` aparece dos veces `ORA-00800: soft external error ... [Set Priority Failed], [VKTM]` y `[LGWR]`. Oracle intenta subir la prioridad de esos procesos y el contenedor no tiene `CAP_SYS_NICE`. Es un error "soft": justo después la base monta y abre (`Completed: ALTER DATABASE OPEN`). ORA-20013 (DBMS_QOPATCH) no apareció en mi tramo del alert log; si sale, es el inventario de parches, que no se puede leer en una imagen de contenedor. Los dos se documentan y se excluyen de las alertas; cualquier otro ORA- se investiga.

## 8.1.4 Parámetros

**12. `v$parameter` frente a `v$spparameter` con `db_files`.** (`20261206T153234Z_07-parametros-cambios.script.log`)
`v$parameter` es el valor en memoria de la instancia en marcha; `v$spparameter`, lo que hay escrito en el SPFILE. `db_files` es estático. `SCOPE=MEMORY` falló con ORA-02095, y con `SCOPE=SPFILE` quedó `200` en memoria y `300` en el SPFILE: un cambio pendiente hasta el próximo arranque. Con `ALTER SYSTEM RESET db_files SCOPE=SPFILE` el SPFILE volvió a "(no especificado)". La verificación final lo confirma: `db_files sin línea pendiente en el SPFILE (FALSE)`.

**13. ¿Qué hace `SCOPE=BOTH` y cuál es el SCOPE por defecto con SPFILE?**
`BOTH` cambia el valor en memoria y en el SPFILE a la vez: se aplica ya y sobrevive al reinicio. En mi evidencia, `open_cursors` quedó en 500 en memoria y en el SPFILE, con el comentario "Lab4: prueba SCOPE=BOTH", y luego lo devolví a 300. Si la instancia arrancó con SPFILE, y la mía lo hizo (bloque 1 de `20261206T153233Z_07-parametros-lectura.spool.log`), el SCOPE por defecto es BOTH.

**14. ¿Por qué PROCESSES rechaza el cambio en memoria aunque v$parameter lo marque IMMEDIATE?**
`v$parameter` marca `processes` como `SYS_MOD = IMMEDIATE`, pero `ALTER SYSTEM SET processes = 250 SCOPE = MEMORY` falló con ORA-02097/ORA-02095. PROCESSES dimensiona estructuras de la SGA que se reservan al arrancar, así que en la práctica es estático: se cambia con `SCOPE=SPFILE` y un reinicio. La metadata orienta; la prueba decide.

**15. ¿Para qué sirve versionar el PFILE? ¿Qué es "configuration drift"?**
El PFILE (`config/initFREE_lab4.ora`, 32 líneas) es una foto legible del SPFILE. `initFREE_lab4_memoria.ora` (122 líneas) muestra además lo que solo está en memoria (`job_queue_processes`, `log_buffer`, `optimizer_mode`…, según `07-pfile`). Si está en Git, un `git diff` entre dos fechas enseña cualquier cambio de configuración. La deriva de configuración es justo eso: cambios que nadie documentó y que alejan el entorno de lo que se cree que es. También sirve de copia buena para arrancar con `STARTUP PFILE=...` si un SPFILE mal editado impide el arranque.

## 8.1.5 Memoria y procesos

**16. ¿Qué modelo de memoria usa mi instancia?** (`20261206T153238Z_08-memoria.spool.log`)
ASMM (Automatic Shared Memory Management). Lo justifican tres parámetros: `memory_target = 0` (y `memory_size = 0`), así que no es AMM; `sga_target = 1536M`, y es Oracle quien reparte la SGA; y `pga_aggregate_target = 512M`, que gestiona la PGA aparte, con un límite duro de `pga_aggregate_limit = 2G`. `db_cache_size = 0` y `shared_pool_size = 0` significan "sin mínimo fijado". El reparto real es: buffer cache 1024 MB, shared pool 384 MB, Shared IO Pool 80 MB y large pool 16 MB.

**17. Cifras del experimento de caché.** (`20261206T153238Z_08-experimento-cache.script.log`)
`ACA_ESTUDIANTES` ocupa 244 bloques (20000 filas). Tras vaciar la caché:
- **Ronda 1 (fría):** 359 lecturas lógicas y 260 físicas. Cada bloque se trae de disco y después se lee de la caché, así que toda física acaba en una lógica. Salen más que los 244 bloques por la cabecera del segmento y por las lecturas recursivas del diccionario, que también se vaciaron con el FLUSH en la primera ejecución.
- **Ronda 2 (caliente):** 247 lecturas lógicas (244 bloques más la cabecera y un par de accesos de control) y **0 físicas**.

Tasa de acierto de la ronda 2: 1 − 0/247 = **100 %**. `v$bh` muestra 245 bloques de la tabla en la caché: los 244 de datos más la cabecera.

**18. ¿Por qué no se suma el RSS de los procesos?**
Porque casi todo el RSS de cada proceso es la SGA compartida, que se cuenta repetida en cada uno. En `20261206T153258Z_09-procesos-so.script.log` cada proceso de background marca entre 83 y 272 MB, y hay 63; sumarlos daría más de 6 GB, cuando `docker stats` dice que el contenedor usa **2,154 GiB** (evidencia 05-instancia-so). La memoria real se mide con `v$sga` y `v$pgastat`, o con `docker stats`.

**19. SPID de LGWR frente a `/proc` y `docker top`.**
`v$process` da **SPID 910** para LGWR (`20261206T153242Z_09-procesos.spool.log`), y `09-procesos-so.sh 910`, que lee `/proc` dentro del contenedor, encuentra `910 ... db_lgwr_FREE`: coinciden. `docker top`, en cambio, muestra el PID del anfitrión. En la evidencia 05-instancia-so, PMON es el 4111 y DBW0 el 4155, frente a 863 y 906 dentro del contenedor. Es el mismo proceso visto desde dos espacios de nombres de PID distintos.

**20. ¿Qué hace PMON y qué hace SMON?**
- **PMON** limpia los procesos de usuario caídos: deshace su transacción con el undo y libera sus bloqueos y recursos. Por ejemplo, si a un usuario se le apaga el portátil en mitad de un UPDATE, PMON lo detecta y libera las filas bloqueadas.
- **SMON** hace la recuperación de instancia al arrancar y limpia los segmentos temporales. Por ejemplo, tras un `SHUTDOWN ABORT`, en el siguiente `STARTUP` SMON aplica el redo y deshace lo no confirmado. En mi alert log se ve "Crash Recovery excluding pdb 2/3 which was cleanly closed".

## 8.1.6 Seguridad y trabajo profesional

**21. ¿Por qué C##OPS_RO y no SYSTEM para observar? ¿Qué no puede hacer?**
Por mínimo privilegio: para mirar no hace falta poder romper. Con SYSTEM, un error en una consulta o un script mal escrito podría modificar o borrar objetos. C##OPS_RO es un usuario común (existe en CDB$ROOT y FREEPDB1 según `20261206T153146Z_02-cuenta-observabilidad.script.log`) con solo `CREATE SESSION`, `SET CONTAINER`, `SELECT_CATALOG_ROLE` y `CONTAINER_DATA=ALL`. No puede modificar datos ni estructuras, cambiar parámetros, crear usuarios ni parar o arrancar la base.

**22. ¿Qué dos vías de exposición de contraseñas corrige este laboratorio?**
1. **Contraseñas literales versionadas:** las de los cinco `ADMIN_*` en V000. Se invalidan con V003 (cuentas de solo esquema).
2. **La contraseña de SYS en la línea de comandos:** el `08` del Lab 3 la pasaba como `sys/$ORACLE_PWD@...`, visible con `ps` y en los eventos de Docker. El `08` v2 usa `/ as sysdba` (autenticación del sistema operativo).

Además, el `05` v2 ya no pasa `ORACLE_PWD` al reutilizar el volumen, y `ro.sh` y `02-cuenta-observabilidad.sh` envían su contraseña por la entrada estándar, nunca como argumento.

## Preguntas tipo examen

| P | Respuesta | Justificación |
|---|---|---|
| P1 | **A, D** | Tras SHUTDOWN IMMEDIATE todos los archivos comparten SCN de checkpoint: la copia es consistente, no necesita redo y abre con STARTUP. No depende de ARCHIVELOG ni de RMAN. |
| P2 | **B** | Sin MOVE DATAFILE (solo EE), el método es OFFLINE, copia con el SO, RENAME (que solo cambia el control file) y ONLINE. Es lo que hace `03-reubicar-datafiles.sh`. |
| P3 | **A, C** | STARTUP_TIME es de la instancia y cambia en cada arranque; CREATED es de la base. El DBID no cambió al recrear el contenedor (1518998245) y una instancia monta una sola base. |
| P4 | **A, C** | En NOMOUNT ya existe la memoria con los parámetros (v$parameter responde) y se puede crear el control file. ARCHIVELOG y RENAME de SYSTEM necesitan MOUNT, y dba_users necesita OPEN. |
| P5 | **B** | `ALTER DATABASE ARCHIVELOG` exige la base montada y no abierta: necesita el control file, pero sin datafiles en uso. |
| P6 | **B** | Con SPFILE, ALTER SYSTEM sin SCOPE equivale a SCOPE=BOTH: memoria y SPFILE. |
| P7 | **C** | PROCESSES es un parámetro de instancia (ISPDB_MODIFIABLE = FALSE). Desde FREEPDB1 da ORA-65040, como en mi evidencia 07. |
| P8 | **A, C** | Se arranca con un PFILE bueno y se regenera el SPFILE desde él. Un RESET en memoria no sirve si la instancia no arranca, y RESETLOGS y ABORT no tienen relación. |
| P9 | **B** | Con MEMORY_TARGET = 0 y SGA_TARGET > 0 hay ASMM: DB_CACHE_SIZE fijado actúa como mínimo y la caché puede crecer por encima de 512 MB, nunca bajar. |
| P10 | **A, D** | La sort area y la memoria de sesión (en servidor dedicado) son privadas del proceso. Shared pool, log buffer y buffer cache están en la SGA. |
| P11 | **C** | El COMMIT espera a que LGWR escriba el redo en los redo logs online. DBWn escribe los bloques después, de forma diferida. |
| P12 | **B, D** | PMON y SMON son obligatorios. ARC0 solo existe en ARCHIVELOG (en mi instancia hay 4 ARCn porque está en ARCHIVELOG), RECO es por transacciones distribuidas y CJQ0 por la cola de jobs. |

## Observaciones sobre mi entorno

- **ARCHIVELOG:** mi base está en ARCHIVELOG (`LOG_MODE=ARCHIVELOG` en las evidencias 00, 01, 05 y 06). Por eso el bloque 3 de `09-procesos` muestra **4 procesos ARCn** (ARC0–ARC3), en lugar de los 0 que espera el enunciado para NOARCHIVELOG. La imagen 23.26.4 crea la base con el archivado activo.
- **`$ORACLE_HOME/dbs` en el volumen:** en esta imagen es un enlace al volumen (`dbconfig/FREE/dbs`), así que el diagnóstico dio "DENTRO del volumen, pero en carpeta no estándar" en lugar de "FUERA". La corrección fue la misma.
