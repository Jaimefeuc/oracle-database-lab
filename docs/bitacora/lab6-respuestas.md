# Lab 6 — Oracle DBA Operations: respuestas

**Alumno:** E036 · Jaime Ferrer (`Jaimefeuc`) · **Issue:** #10 · **Branch:** `chore/10-administracion-operativa`
**Entorno:** Oracle AI Database 26ai Free en Docker (`oralab-26ai`, contenedor `7f385314d083`, DBID 1518998245) sobre WSL2.

Cito la evidencia por su nombre en `docs/bitacora/lab6/evidencia/` (sin la marca de tiempo cuando no hay ambigüedad).

## Diferencias de mi entorno respecto al enunciado

- **Uso la imagen oficial de Oracle**, no la de la comunidad. Por eso:
  - `common_user_prefix = C##` (en el enunciado sale vacío);
  - el perfil DEFAULT trae FAILED_LOGIN_ATTEMPTS = 10 y PASSWORD_LIFE_TIME = 180 (no UNLIMITED);
  - `adrci` y `tkprof` sí están, así que en `07-adr-trazas` aparece la salida de los dos;
  - no salen los ORA-20013/ORA-06512 de DBMS_QOPATCH.
- **Mis grupos de redo son de 200 MB** (el enunciado muestra 20 MB) y los archivados anteriores a la FRA del Lab 5 siguen en `$ORACLE_HOME/dbs/arch1_*.dbf` (lo explico en H.3).
- **En 04-deltas DB time no fue igual a DB CPU**: la instancia llevaba 1 minuto arriba y la caché estaba fría (pregunta 10).

## Línea base y ruido conocido (Partes B y C)

Errores del alert log que esperaba ver y no persigo en cada arranque (`02-estados-pdb.script.log`, bloque 4 de `validar-arranque`):

| Error | Veces | Por qué sale | Clasificación |
|---|---|---|---|
| ORA-00800 Set Priority Failed [LGWR] / [VKTM] | 18 | El contenedor no deja a Oracle subir la prioridad de LGWR y VKTM. Sale en cada arranque, y hoy hubo muchos (copias, simulacros del Lab 5 y dos reinicios de la Parte C) | Ruido conocido |
| ORA-01113, ORA-01110, ORA-63999 | 2 + 1 + 1 | Simulacro D del Lab 5 (borrado de `academia01.dbf` y reapertura de FREEPDB1) | Efecto del Lab 5 |
| ORA-00202, ORA-00210 | 1 + 1 | Simulacro B del Lab 5 (borrado de `control03.ctl`) | Efecto del Lab 5 |
| ORA-65019 | 2 | Paso 2 de `02-estados-pdb`: reabrir sin cerrar, provocado a propósito | Efecto del Lab 6 |

---

## Preguntas de comprobación

### Partes A-C · Rol operativo, parámetros y estados

**1. Errores ORA- en 24 h en la Parte B.**
**38** (`01-turno.script.log`, bloque 4). Casi todos son de hoy:
- los cuatro simulacros de fallo del Lab 5 (control file, datafile y cierre forzado de FREEPDB1, de 16:14 a 16:26 UTC);
- los ORA-00800 de cada arranque, y hoy la instancia arrancó muchas veces (copias en frío, simulacros y el reinicio de Docker del `.bat`).

El número solo no es una alarma porque no dice nada sin una línea base y sin agrupar por tipo: 38 errores conocidos y explicados valen menos que un solo ORA- nuevo. Durante la guardia subió a **47** (`08-turno-inc2`): los 9 nuevos son los de la Parte C (dos reinicios y ORA-65019 provocado). Es la diferencia lo que hay que explicar, no el total.

**2. Ventana del miércoles** (`01-automatizacion`, bloque 2).
`WEDNESDAY_WINDOW`: `byday=WED;byhour=22;byminute=0`. Empieza a las **22:00** y dura **4 horas**, habilitada. En ella corren los tres clientes de AutoTask (bloque 1, todos ENABLED):
- `auto optimizer stats collection`: estadísticas del optimizador;
- `auto space advisor`: Segment Advisor;
- `sql tuning advisor`.

Una carga nocturna de Academia que empezara a las 22:00 competiría con ellos.

**3. V$SPPARAMETER frente a V$PARAMETER tras SCOPE = SPFILE** (`02-parametros.script.log`, paso 5).
- **SPFILE (archivo):** `db_files = 250`, ISSPECIFIED TRUE.
- **MEMORIA (en uso):** 200.

El cambio quedó pendiente: el archivo dice una cosa y la instancia hace otra. Sin el RESET, en el siguiente reinicio la instancia habría arrancado con `db_files = 250` sin que nadie lo recordara. Aquí sería un cambio inocuo, pero con otro parámetro sería una avería que aparece semanas después, en un reinicio que nadie relaciona con el cambio.

**4. ¿Por qué RESET valía para db_files y no para processes?**
RESET no vuelve al valor anterior: quita la línea del SPFILE, y el parámetro vuelve a su valor por defecto.
- **db_files** no estaba fijado. En la red de seguridad del paso 2 (`*_02-init_desde_spfile.ora`, 34 líneas, listado en `02-pfile-comparar.script.log`) no hay ninguna línea `db_files`, y el paso 5 lo confirma: «SPFILE (antes) (sin fijar) FALSE». Quitar la línea dejaba el SPFILE exactamente como estaba.
- **processes** sí está fijado: la línea **`*.processes=200`** del mismo PFILE. Un RESET lo habría devuelto al valor por defecto en el próximo arranque. La vuelta atrás correcta sería volver a poner 200.

**5. Reinicio sin estado guardado** (`02-estados-pdb.script.log`, paso 4).
C##OPS_RO, entrando por el servicio `freepdb1`, recibió **ORA-01109: database not open**. La instancia decía «Database opened» porque `STARTUP` abre el **CDB** (CDB$ROOT). Sin `SAVE STATE`, FREEPDB1 se quedó en **MOUNTED** («(sin estado guardado)»). El listener sigue conociendo el servicio por defecto de la PDB y entrega la conexión, pero la PDB no está abierta. Para la aplicación la base estaba caída aunque el comando dijera lo contrario. Tras `OPEN` y `SAVE STATE`, el segundo reinicio dejó FREEPDB1 en READ WRITE con estado guardado OPEN.

### Partes D-E · Servicios, sesiones y diccionario

**6. SID, SPID y evento de la sesión de la aplicación** (`03-sesiones.script.log`, paso 3).
- **SID 58**, SERIAL# 42272, **SPID 1759** (`oracleFREE (LOCAL=NO)`, State S, 172 724 kB de RSS).
- **Evento `PL/SQL lock timer`**: estaba dentro de `DBMS_SESSION.SLEEP`.
- **MODULE = matriculas** y **ACTION = cierre-periodo** dicen qué parte de la aplicación hace qué.
- **CLIENT_IDENTIFIER = ana.garcia@ucam** dice para qué persona trabaja.

USERNAME solo diría APP_ACADEMIA, que es igual para todas las sesiones de la aplicación. Con los otros tres sé a quién llamar y qué proceso de negocio se vería afectado si la intervengo.

**7. CANCEL SQL frente a KILL SESSION** (pasos 4 y 5).
- **Tras CANCEL SQL: 1 transacción abierta.** La aplicación recibió ORA-01013 en el `SLEEP`, siguió conectada («sigo viva») y su `UPDATE` seguía sin confirmar.
- **Tras KILL SESSION … IMMEDIATE:** ORA-00031 (marcada para terminar), **0 sesiones** de la aplicación vivas, y la aplicación recibió ORA-00028 y ORA-03114.
- **La fila 101 quedó en ACTIVO.** El `UPDATE` a EGRESADO no se había confirmado y PMON lo deshizo al morir la sesión: terminar una sesión nunca confirma su trabajo. El alert log dejó escrito quién la terminó: `KILL SESSION for sid=(58, 42272)`, desde la sesión de SYS `46,65389`.

**8. common_user_prefix** (`03-cuenta-app.script.log`).
Vale **`C##`**: cualquier usuario común tiene que llamarse `C##algo` (por eso existe C##OPS_RO y no OPS_RO). Si intento crear un usuario común sin ese prefijo, Oracle lo rechaza. Una cuenta sin prefijo solo puede ser local de una PDB, como APP_ACADEMIA (COMMON = NO).

**9. Las tres miradas con mis cifras** (`04-tres-miradas.script.log`):

| Vista | C##OPS_RO en la raíz | C##OPS_RO en FREEPDB1 | APP_ACADEMIA por academia_app |
|---|---|---|---|
| ALL_TABLES de ADMIN_ACADEMIA | 0 | 0 | **1** |
| DBA_USERS | 37 | 47 | ORA-00942 |
| CDB_USERS | con_id 1 → 37 · con_id 3 → 47 | con_id 3 → 47 | ORA-00942 |
| V$DATAFILE | 17 | 10 | ORA-00942 |

Una diferencia: **CDB_USERS desde la raíz ve dos contenedores, y desde FREEPDB1 solo uno**, con la misma cuenta y el mismo `CONTAINER_DATA = ALL` (`04-diccionario`, bloque 6: ALL_CONTAINERS = Y). CONTAINER_DATA solo amplía lo que se ve **desde la raíz**: dentro de una PDB, las vistas CDB_ se limitan a ese contenedor. Otra: APP_ACADEMIA ve 1 tabla de ADMIN_ACADEMIA en ALL_TABLES y C##OPS_RO ninguna. ALL_ muestra lo que puedes **usar**, la aplicación tiene SELECT sobre ACA_ESTUDIANTES, y SELECT_CATALOG_ROLE deja leer el catálogo, no los datos.

**10. Delta de la carga** (`04-deltas.script.log`).
Los 10 recorridos completos de PEDIDO costaron:
- **53 812 lecturas lógicas, 5 381 por recorrido**: los ~5 300 bloques de PEDIDO del Lab 5;
- **DB time 1,63 s** y **DB CPU 0,38 s**, en 1,62 s de reloj.

En mi ejecución **DB time es más de 4 veces DB CPU**: 1,25 s fueron esperas, no CPU. Es coherente con el bloque 5: la clase **User I/O** acumulaba 2,3 s y 2 820 esperas. La instancia llevaba 1 minuto arriba (reinicio de la Parte C) y PEDIDO no estaba en la caché, así que hubo que leerlo de disco. En el enunciado, con la caché caliente, DB time ≈ DB CPU porque todo fue CPU. La relación entre los dos dice dónde se fue el tiempo: si son parecidos, se trabajó; si DB time es mucho mayor, se esperó, y V$SYSTEM_EVENT dice a qué.

### Partes F-G · Espacio y acceso

**11. TBS_ACADEMIA_HIST antes de la carga** (`05-almacenamiento.script.log`, bloque 2).
- **Asignado 10 MB**: lo que ocupa hoy el datafile.
- **Libre 3,9 MB**: dentro de lo asignado.
- **Máximo 40 MB**: lo que puede alcanzar con AUTOEXTEND.

DBA_TABLESPACE_USAGE_METRICS: 776 de 5 120 bloques, **15,16 % sobre el máximo**. Para alertar uso el **% sobre el máximo**. El «libre» engaña: con 3,9 MB libres de 10 parece que va a llenarse, y aún puede crecer hasta 40. Con un umbral sobre lo asignado saltarían alarmas falsas en cada crecimiento normal. El umbral que fijé (aviso 80 %, crítico 95 %, bloque 7) mide contra el máximo.

**12. ORA-01950 y ORA-01536** (bloques 4 y 5).
Insertó **SYS** (el script corre como SYSDBA), pero el segmento iba a ser de **CARGA_HIST**: la cuota la **paga el dueño del segmento**, no quien inserta. Por eso salió ORA-01950 aunque SYS tenga UNLIMITED TABLESPACE. Ampliar el tablespace no habría resuelto el ORA-01536: el tablespace tenía sitio (máximo 40 MB y solo 2 MB en uso) y lo que faltaba era **permiso para usarlo**. La cuota de 2 MB (MAX_BYTES 2 097 152) estaba agotada. El remedio es la cuota del dueño.

**13. Carga reanudable** (`05-resumable.script.log`).
La carga empezó a las **17:15:05** (INICIO). `CDB_RESUMABLE` la mostró **SUSPENDED** desde las 17:15:05 con ORA-01536 pendiente, y la sesión 58 estaba en el evento `statement suspended, wait error to be cleared`. El DBA subió la cuota a 30 MB 12 s después, y la carga terminó a las **17:15:23** (FIN) con 20 000 filas: unos **12-15 s suspendida** de los 18 s totales, sin fallar ni deshacer nada. En el alert log quedaron dos líneas:
- `FREEPDB1(3):statement in resumable session 'carga-historico' was suspended due to`
- `FREEPDB1(3):statement in resumable session 'carga-historico' was resumed`

**14. Antes y después del SHRINK** (`05-hwm-shrink.script.log`):

| Momento | Filas | Bloques | MB | Cuota usada |
|---|---|---|---|---|
| Antes del DELETE | 20 000 | 2 944 | 23 | 23 MB (`05-resumable`) |
| Tras el DELETE | 2 000 | **2 944** | **23** | 23 MB |
| Tras SHRINK SPACE | 2 000 | **304** | **2,4** | **2,4 MB** |

El DELETE no devolvió espacio porque solo vacía filas dentro de los bloques. El segmento conserva sus extensiones y la marca de agua alta (HWM) se queda donde estaba, así que un recorrido completo seguiría leyendo los 2 944 bloques. SHRINK SPACE (con ROW MOVEMENT, porque mueve filas y cambia su ROWID) compacta, baja la HWM y devuelve las extensiones: la cuota consumida también baja.

**15. Perfil DEFAULT y PRF_PERSONAS** (`06-gobierno-acceso.script.log`, bloque 1).
Mi perfil DEFAULT:
- FAILED_LOGIN_ATTEMPTS **10**, PASSWORD_LOCK_TIME **1**;
- PASSWORD_LIFE_TIME **180**, PASSWORD_GRACE_TIME 7, INACTIVE_ACCOUNT_TIME 365;
- PASSWORD_REUSE_MAX/TIME UNLIMITED;
- **PASSWORD_VERIFY_FUNCTION NULL**: sin control de complejidad.

Dos límites de PRF_PERSONAS justificados para una persona de secretaría:
- **FAILED_LOGIN_ATTEMPTS 3.** Una persona que se equivoca tres veces seguidas o ha olvidado la contraseña (se le atiende) o es alguien probando contraseñas (se debe frenar). Lo vi en G.2: tres intentos dejaron a Ana en **LOCKED(TIMED)** y ni la contraseña correcta entraba (ORA-28000).
- **PASSWORD_VERIFY_FUNCTION ora12c_verify_function.** La complejidad la exige la base, no la buena voluntad: «corta» fue rechazada con **ORA-28003 / ORA-20000: password length less than 8 characters**.

Como tercero, INACTIVE_ACCOUNT_TIME 90 cierra solas las cuentas de quien deja de usarlas (bajas que nadie comunica).

**16. ¿Por qué Ana leyó ACA_MATRICULAS?** (`06-probar-acceso.script.log`, bloque 1).
Por el **privilegio de esquema** `SELECT ANY TABLE ON SCHEMA admin_academia`, concedido a ROL_LECTURA_ACADEMIA. Ese rol está dentro de ROL_SECRETARIA_ACADEMIA, que es el que tiene Ana (sus roles activos son los dos). El privilegio cubre **todas** las tablas actuales y futuras de ese esquema, así que leyó **60 000 matrículas** sin que nadie le concediera la tabla por nombre. Al cambiar el nombre de un alumno obtuvo **ORA-41900: missing UPDATE privilege on "ADMIN_ACADEMIA"."ACA_ESTUDIANTES"**: solo tiene UPDATE sobre la columna ESTADO (privilegio de columna). El DELETE dio el mismo error, con DELETE.

### Partes H-I · Objetos, diagnóstico y guardia

**17. Invalidaciones por cada cambio de columna** (`07-objetos.script.log`).
- **Columna nueva `telefono`:** nada se invalida. Oracle registra dependencias **de grano fino** (qué columnas usa cada objeto), y nadie usa una columna que no existía.
- **Ampliar `email_institucional`:** solo **V_CONTACTO_LAB6** pasa a INVALID, la única que la usa.
- **Ampliar `nombres`:** **V_ACTIVOS_LAB6** pasa a INVALID y, **en cascada, F_TOTAL_ACTIVOS_LAB6**, porque la función depende de la vista (DBA_DEPENDENCIES: F_TOTAL_ACTIVOS_LAB6 → V_ACTIVOS_LAB6 → ACA_EST_LAB6).

La primera llamada a la función la recompiló sola (17 600 activos), y `UTL_RECOMP.RECOMP_SERIAL` dejó también V_CONTACTO_LAB6 en VALID. Al final, 0 inválidos en los esquemas de negocio.

**18. Advisors de memoria** (`07-memoria.script.log`, bloque 5).
- **SGA:** duplicarla (factor 2, 3 072 MB) deja ESTD_DB_TIME_FACTOR en **1** y las lecturas físicas en 25 042, igual que el tamaño actual (1 536 MB). **No mejoraría el DB time.** Bajarla a la mitad (768 MB) sí subiría las lecturas físicas (25 758).
- **PGA:** con 384 MB (factor 0,75) no hay sobreasignaciones (OVERALLOC 0), pero con 256 MB (factor 0,5) o menos sí (OVERALLOC 1). Tendría sobreasignaciones **por debajo de 384 MB**; el objetivo actual es 512 MB. V$PGASTAT confirma que hoy basta: over allocation count 0 y cache hit 100 %.

**19. Lecturas lógicas de la consulta de la aplicación según la traza** (`07-adr-trazas.script.log`).
**247 lecturas lógicas** para 1 fila. Lo dice la línea `FETCH #132878015904896:c=0,e=3173,p=0,cr=247,cu=0,mis=0,r=1,...` (**cr=247** consistent reads, **r=1** fila, p=0 sin lecturas físicas). tkprof lo confirma: columna `query` = 247 en la línea Fetch.

**20. La guardia, una línea por incidente** (detalle en `docs/bitacora/lab6-guardia.md`):

| Incidente | Evidencia clave | Intervención | Validación |
|---|---|---|---|
| INC-601 | Sesión 58 (ANA_GARCIA) en `enq: TX - row lock contention` con bloqueador 177 (APP_ACADEMIA, `matriculas/cierre-periodo`, dormida, 1 registro de undo) | `ALTER SYSTEM KILL SESSION '177,46914' IMMEDIATE;` | 0 sesiones bloqueadas y alumno 101 en ACTIVO, el valor que guardó Ana |
| INC-602 | Base OPEN y FREEPDB1 READ WRITE, pero `academia_app` ARRANCADO = NO y ORA-12514 en la aplicación | `DBMS_SERVICE.START_SERVICE('academia_app')` + `SAVE STATE` | El listener anuncia `academia_app` y la aplicación lee 20 000 estudiantes |
| INC-603 | APP_ACADEMIA en LOCKED (no TIMED) desde las 17:16, con perfil DEFAULT: bloqueo manual del script de bajas | `ALTER USER app_academia ACCOUNT UNLOCK;` | APP_ACADEMIA OPEN y la aplicación lee 20 000 estudiantes |

---

## Preguntas tipo examen de cada Parte

| P | Resp. | Justificación (y dónde lo vi) |
|---|---|---|
| B1 | **B** | NONE = ningún umbral: MMON no avisará. Así estaban TBS_ACADEMIA y TBS_TIENDASUR (`01-automatizacion`, bloque 3), y por eso fijé 80/95 en TBS_ACADEMIA_HIST. |
| C1 | **B** | db_files es estático (ISSYS_MODIFIABLE FALSE): SCOPE = SPFILE se acepta y vale en el próximo arranque (`02-parametros`, paso 5). |
| C2 | **A, C** | Abrirla y, con la PDB abierta, SAVE STATE (`02-estados-pdb`, paso 5). DISCARD STATE es justo lo contrario. |
| D1 | **B** | CANCEL SQL cancela la llamada y conserva la sesión y la transacción (1 transacción abierta tras el CANCEL). |
| E1 | **B** | Desde FREEPDB1, CDB_USERS solo devuelve con_id 3 (47 usuarios), aunque C##OPS_RO tenga CONTAINER_DATA = ALL. |
| F1 | **C** | La cuota la paga el dueño del segmento (HIST), no quien inserta (APP). |
| G1 | **B** | Sistema con ADMIN OPTION: no hay cascada. Objeto con GRANT OPTION: cae (`06-cascada`: U6_B conserva CREATE SESSION y se queda con 0 privilegios de objeto). |
| G2 | **B** | Privilegio de esquema: todas las tablas actuales y futuras de ese esquema, solo de ese (Ana leyó ACA_MATRICULAS). |
| H1 | **B** | Tras MOVE, IX_EST_LAB6_ESTADO quedó UNUSABLE sin dar error, y el optimizador lo ignora (`07-objetos`, paso 7). |

## Simulacro de examen 1Z0-182

| S | Resp. | Parte | Justificación |
|---|---|---|---|
| S1 | **B** | B, F | MMON genera las alertas de umbral (DBA_OUTSTANDING_ALERTS). |
| S2 | **C** | C | DEFERRED: solo las sesiones nuevas (sort_area_size en `02-parametros`). |
| S3 | **B** | C | FROM MEMORY incluye lo calculado por Oracle: 125 líneas frente a 34 del SPFILE. |
| S4 | **B, C** | C | OPEN READ WRITE FORCE, o cerrar y abrir. Sin cerrar da ORA-65019, como en mi paso 2. |
| S5 | **C** | C | DBA_PDB_SAVED_STATES (la usa `validar-arranque.sql`). |
| S6 | **B** | C | ORA-01035 para C##OPS_RO con FREEPDB1 en RESTRICTED. |
| S7 | **A** | D | DBMS_SERVICE.CREATE_SERVICE / START_SERVICE (`03-servicio.sql`). |
| S8 | **B** | D | V$SESSION.PADDR = V$PROCESS.ADDR (así salió el SPID 1759). |
| S9 | **C** | D | Sigue abierta: 1 transacción tras CANCEL SQL. |
| S10 | **C** | D | `USER is "PUBLIC"` al entrar como SYSOPER. |
| S11 | **B** | E | V$CON_SYSMETRIC: dentro de la PDB, V$SYSMETRIC sale vacía. |
| S12 | **A, C** | E | CPU de primer plano + esperas no Idle (en mi delta, 0,38 s de CPU + 1,25 s de esperas = 1,63 s de DB time). |
| S13 | **B** | F | La cuota la paga el dueño del segmento (ORA-01950 de CARGA_HIST con SYS insertando). |
| S14 | **A, C** | F | ORA-30041 en temporal (lo provoqué con TEMP) y también en undo. |
| S15 | **A, C** | F | Suspendida hasta el timeout y visible en DBA_RESUMABLE / CDB_RESUMABLE (SUSPENDED). |
| S16 | **B** | F | ROW MOVEMENT y ASSM (SEGMENT SPACE MANAGEMENT AUTO). |
| S17 | **B** | G | LOCKED(TIMED), como Ana tras tres intentos. |
| S18 | **B** | G | ADMIN OPTION no propaga la revocación (U6_B conserva CREATE SESSION). |
| S19 | **A, B** | H | MOVE sin UPDATE INDEXES (mi paso 7) y ALTER INDEX … UNUSABLE. |
| S20 | **B** | H | DBMS_MONITOR.SESSION_TRACE_ENABLE (traza `FREE_ora_2257_lab6_app.trc`). |
| S21 | **C** | H | DIAGNOSTIC_DEST (`*.diagnostic_dest='/opt/oracle'` en mi PFILE; ADR Base /opt/oracle). |
| S22 | **C** | I | Primero identificar al bloqueador y qué hace (INC-601: la 177, `matriculas/cierre-periodo`). |

## Notas de la Parte H

- **Archivos críticos** (`07-archivos-criticos.script.log`):
  - 3 control files y 3 grupos de redo de **200 MB** con 2 miembros cada uno.
  - SPFILE y password file en `$ORACLE_HOME/dbs`, pero enlazados al volumen.
  - FRA con 112 de 4 096 MB, 22 archivados en disco y la última pieza RMAN de las 16:25 (simulacro D del Lab 5).
  - Solo SYS puede entrar como SYSDBA/SYSOPER por el password file.
  - El `ls` de `dbs/` muestra también los `arch1_*.dbf` (unos 2 GB): los archivados de antes de configurar la FRA en el Lab 5, que la FRA no gestiona. Los anoto como tarea: copiarlos con RMAN y borrarlos con `DELETE INPUT`.
- **ADR** (`07-adr-trazas`): 1 problema (ORA 800) con 30 incidentes, el ruido de Set Priority Failed. `adrci` sí está en mi imagen y muestra el mismo problema.
