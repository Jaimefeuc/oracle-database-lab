# Lab 6 · Guardia nocturna: postmortems sin culpables

Tres incidentes abiertos con `scripts/lab6/08-guardia.sh` el 2026-12-06 entre las 17:16 y las 17:17 UTC. Todos se diagnosticaron con `08-diagnostico.sql` como C##OPS_RO (solo lectura) antes de tocar nada. Se resolvieron con una sola sentencia como SYSDBA (`08-resolver.sh`) y se validaron por el camino del consumidor: la aplicación entrando por `academia_app` (`08-validar-app.sql`). No hizo falta `08-guardia.sh limpiar`.

## INC-601 · La pantalla de secretaría se queda colgada al guardar la ficha del alumno 101

- **Detección:** 17:16 UTC. Aviso de Ana García (secretaría) por ticket de prioridad ALTA (`08-guardia-inc1.script.log`).
- **Impacto:** Ana no pudo guardar la ficha del alumno 101. Su sesión estuvo colgada unos 18 s, desde las 17:16:15 hasta la intervención de las 17:16:33; ASH registra la espera de 17:16:27 a 17:16:32. Ninguna otra pantalla ni otro alumno se vieron afectados.
- **Diagnóstico** (`08-diagnostico-inc1.script.log`):
  - Sección 1: la sesión 58 (ANA_GARCIA, módulo `secretaria`, acción `ficha-alumno`) esperaba en **`enq: TX - row lock contention`** (clase Application) con **BLOQUEADOR = 177**.
  - La 177 era APP_ACADEMIA, módulo `matriculas`, acción `cierre-periodo`, en `PL/SQL lock timer` (dormida, sin trabajar).
  - Sección 2: la fila exacta era ACA_ESTUDIANTES, bloque 781, fila 5.
  - Sección 3: la 177 **tiene** el TX 196612/636 en modo 6 con BLOCK = 1, y la 58 lo **pide** (REQUEST = 6).
  - Sección 4: la transacción de la 177 tenía solo **1 bloque y 1 registro de undo**, desde las 17:16:15.
  - Sección 5: ASH guardó la espera segundo a segundo.
- **Causa raíz:** el proceso de cierre de periodo de la aplicación de matrículas modifica la fila del alumno y deja la transacción abierta mientras espera (un `SLEEP` de 15 minutos sin `COMMIT`). Cualquier escritura de otra persona sobre esa fila espera sin límite: la aplicación de secretaría no pone tiempo máximo a sus `UPDATE`. No es un fallo de la base: es una sesión esperando a otra.
- **Intervención:** `ALTER SYSTEM KILL SESSION '177,46914' IMMEDIATE;` (`08-intervencion-inc1.script.log`). Era la intervención más pequeña porque actúa sobre una sola sesión, que estaba dormida, y solo había 1 registro de undo que deshacer (rollback instantáneo y sin trabajo útil perdido). Antes descarté CANCEL SQL: cancelaría el `SLEEP`, pero la transacción y el bloqueo seguirían abiertos. En producción, antes del KILL avisaría al equipo de matrículas, dueño de esa sesión.
- **Validación** (`08-validacion-inc1.script.log`): **0 sesiones bloqueadas**. No queda ninguna sesión de APP_ACADEMIA ni de ANA_GARCIA: el `UPDATE` de Ana se completó con su `COMMIT` y la sesión terminó. El **alumno 101 está en ACTIVO**, que es lo que guardó Ana.
- **Acción preventiva:**
  - Pedir al equipo de matrículas que el cierre de periodo confirme cada lote y no espere con transacciones abiertas.
  - En secretaría, usar `SELECT ... FOR UPDATE WAIT 5` antes de guardar, para mostrar «la ficha está en uso» en vez de colgarse.
  - Añadir a la lista de turno una alerta cuando una sesión lleve más de 60 s bloqueando a otra (la sección 6 de `turno.sql` ya cuenta las sesiones bloqueadas; falta el umbral de tiempo).

## INC-602 · La aplicación no conecta: ORA-12514

- **Detección:** 17:16 UTC. Aviso del equipo de matrículas por ticket de prioridad CRÍTICA (`08-guardia-inc2.script.log`).
- **Impacto:** ninguna instancia de la aplicación de matrículas podía conectarse. El síntoma, reproducido a las 17:16:39, duró hasta la intervención de las 17:16:46. Secretaría (servicio `freepdb1`) no se vio afectada.
- **Diagnóstico:**
  - `08-sintoma-inc2.script.log`: la aplicación recibe **ORA-12514: Service academia_app is not registered with the listener**, y `lsnrctl status` solo anuncia `freepdb1`.
  - La lista de turno (`08-turno-inc2.script.log`) demuestra que **la base no está caída**: instancia OPEN/ALLOWED, base READ WRITE en ARCHIVELOG y FREEPDB1 READ WRITE sin RESTRICTED.
  - `08-diagnostico-inc2.script.log`, sección 6: `academia_app` **existe** en la PDB pero **ARRANCADO = NO**.
- **Causa raíz:** el servicio `academia_app` se paró (`DBMS_SERVICE.STOP_SERVICE`) con la PDB abierta. Un servicio parado no se anuncia al listener, y el listener responde ORA-12514 aunque la base esté perfectamente. Nada vigilaba que los servicios definidos estuvieran arrancados.
- **Intervención** (`08-intervencion-inc2.script.log`), en FREEPDB1: `EXEC DBMS_SERVICE.START_SERVICE('academia_app')` y `ALTER PLUGGABLE DATABASE FREEPDB1 SAVE STATE;`. Es el menor cambio útil: arrancar un servicio, sin reiniciar la base ni tocar el listener. El SAVE STATE vuelve a guardar el estado con el servicio arrancado, para que un reinicio no lo deje parado (Parte C).
- **Validación** (`08-validacion-inc2.script.log`):
  - `lsnrctl status` anuncia de nuevo `academia_app` (READY).
  - La aplicación entra por `academia_app` y lee los **20 000 estudiantes**.
  - `DBA_PDB_SAVED_STATES` dice FREEPDB1 **OPEN** y `V$ACTIVE_SERVICES` muestra `academia_app` en el contenedor 3.
- **Acción preventiva:**
  - Añadir a `turno.sql` la comparación de la sección 6 de `08-diagnostico.sql` (servicios que existen frente a servicios arrancados), con alerta si alguno sale NO.
  - Que cualquier parada de un servicio de aplicación pase por el procedimiento de cambios, con su vuelta atrás escrita.

## INC-603 · La aplicación no entra: ORA-28000

- **Detección:** 17:16 UTC. Aviso del equipo de matrículas tras el despliegue, con la nota del turno de tarde sobre el script trimestral de bajas (`08-guardia-inc3.script.log`).
- **Impacto:** la aplicación de matrículas no podía iniciar sesión. El síntoma, reproducido a las 17:16:50, duró hasta la intervención de las 17:16:56.
- **Diagnóstico:**
  - `08-sintoma-inc3.script.log`: la aplicación recibe **ORA-28000: The account is locked**.
  - `08-diagnostico-inc3.script.log`, sección 7: APP_ACADEMIA aparece en estado **LOCKED** (no LOCKED(TIMED)), bloqueada a las 17:16, con perfil DEFAULT y 10 intentos permitidos.
  - **LOCKED sin TIMED** significa un bloqueo manual (`ALTER USER ... ACCOUNT LOCK`), no intentos fallidos: estos habrían dado LOCKED(TIMED), como le pasó a Ana en la Parte G.
  - Los servicios estaban arrancados (sección 6: ambos SI) y no había bloqueos (secciones 1 a 4 vacías), así que el problema era solo la cuenta.
- **Causa raíz:** el script trimestral de bajas bloquea cuentas sin distinguir las de personas de las de aplicación. APP_ACADEMIA no es una persona que se haya ido: es la cuenta de servicio de matrículas.
- **Intervención** (`08-intervencion-inc3.script.log`), en FREEPDB1: `ALTER USER app_academia ACCOUNT UNLOCK;`. Es el menor cambio útil: una cuenta, sin cambiar su contraseña (la aplicación no la había cambiado y no habría que redesplegar) ni sus privilegios.
- **Validación** (`08-validacion-inc3.script.log`): APP_ACADEMIA está **OPEN** y la aplicación entra por `academia_app` y lee los **20 000 estudiantes**.
- **Acción preventiva:**
  - Corregir el script de bajas para que solo actúe sobre cuentas nominales: las que tienen el perfil PRF_PERSONAS de la Parte G, nunca las de aplicación.
  - Dar a las cuentas de aplicación su propio perfil, para poder excluirlas por perfil.
  - Ejecutar el script primero en modo «solo listar», con revisión del responsable antes de bloquear nada.
  - Añadir a la lista de turno la sección 7 del diagnóstico (cuentas no Oracle que no están OPEN).
