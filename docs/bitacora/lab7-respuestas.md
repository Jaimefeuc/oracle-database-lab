# Laboratorio 7 · Respuestas · E036

Todas las cifras salen de mis evidencias en `docs/bitacora/lab7/evidencia/` (contenedor 7f385314d083, DBID 1518998245, Oracle 26ai Free con 2 CPU). Para abreviar, `casos/` y `incidentes/` son subcarpetas de esa ruta.

## Parte B · C01 · Más sesiones no es más rendimiento
1. **Cifras por número de sesiones:**
   - Con 1 sesión: 3,1 llamadas/s y p95 de 381,5 ms.
   - Con 8 sesiones: 7,1 llamadas/s y p95 de 1 703,1 ms (`casos/20261206T183226Z_C01_entender.txt`).
   - Con 2 sesiones: 6,6 llamadas/s y p95 de 348 ms (`casos/20261206T183309Z_C01_validar.txt`).

   Recomiendo un pool de 2 sesiones, igual a CPU_COUNT. Da el 93 % del throughput de 8 sesiones con una latencia 4,9 veces menor. A partir de ahí, cada sesión de más solo se suma a la cola.
2. **Evento dominante con 8 sesiones:** domina `resmgr:cpu quantum`, con 248 de 360 muestras (68,9 %). Solo el 31,1 % es ON CPU, y el AAS es de 8,7 frente a CPU_COUNT = 2 (`casos/20261206T183227Z_C01_diagnosticar.txt`). En Oracle Free el gestor de recursos limita la instancia a 2 CPU, así que esa espera es la cola de turno de CPU: tiempo de espera, no trabajo.
3. **Ley de Little (N = X · R):**
   - 1 sesión: 3,1 × 0,305 s = 0,9.
   - 2 sesiones: 6,6 × 0,299 s = 2,0.
   - 8 sesiones: 7,1 × 1,099 s = 7,8 (`casos/20261206T183310Z_C01_observar.txt`).

   Se cumple en las tres. Entre 2 y 8 sesiones el throughput casi no se mueve (6,6 → 7,1), así que multiplicar la concurrencia por 4 solo multiplica el tiempo de respuesta medio por 3,7.

## Parte C · C03 · Literales y análisis completos
1. **Las tres versiones (5 000 fichas cada una):**
   - Literales: 5 047 hard parses y 4 760 ms, de los que 4 200 ms (el 88 %) son de análisis.
   - Variables de enlace: 29 hard parses y 340 ms.
   - CURSOR_SHARING = FORCE: 28 hard parses y 510 ms.

   Fuentes: `casos/20261206T183320Z_C03_diagnosticar.txt` y `casos/20261206T183326Z_C03_observar.txt`. Con literales quedaron 807 cursores en la shared pool frente a 1 con variables (`casos/20261206T183324Z_C03_validar.txt`).
2. **Por qué FORCE es un puente:** FORCE cambia el texto antes de analizarlo (el literal pasa a `:"SYS_B_0"`, un cursor con 5 000 ejecuciones). Pero sigue costando más que la cura (510 frente a 340 ms) y afecta a todos los literales, también a los que dan selectividad al optimizador. Además oculta el defecto de la aplicación, que es donde se corrige.

   Lo que delata los literales en V$SQL es la FORCE_MATCHING_SIGNATURE. En mi diagnóstico, 766 SQL_ID distintos con una ejecución cada uno comparten la misma firma (14573098645096361820): son la misma sentencia con distinto literal.

## Parte C · C04 · El informe que se desborda a TEMP
1. **Antes y después del cambio:**
   - Informe heredado: escribe 5 456 bloques en TEMP (42,6 MB), con una pasada (1 PASS) y política MANUAL. Necesitaba 48 MB y solo pudo usar 1 016 KB. Tardó 23 780 ms (`casos/20261206T183352Z_C04_diagnosticar.txt`).
   - Sin el disparador: el mismo informe completo tarda 1 200 ms, sin TEMP y OPTIMAL (63,7 MB en memoria).
   - TOP 100: 160 ms, sin TEMP y OPTIMAL (`casos/20261206T183359Z_C04_observar.txt`).

   El disparador de logon `T6.C04_LEGADO` ponía la sesión de T6_INF en `workarea_size_policy = MANUAL` con `sort_area_size` de 1 MB. Así ignoraba la PGA automática, aunque la instancia tenía memoria de sobra.

   En mi equipo el desbordamiento a TEMP pesa mucho más que en el de referencia: 23,8 s frente a 1,2 s.
2. **Por qué el TOP 100 cabe en memoria:** con `FETCH FIRST 100 ROWS ONLY` el plan es un SORT ORDER BY STOPKEY, que solo guarda las 100 mejores filas mientras recorre la tabla. Su área de trabajo necesita 0,0 MB. El informe completo tiene que ordenar el millón de filas entero antes de devolver la primera, y eso son unos 48-64 MB.

## Parte D · C07 · EXPLAIN PLAN frente al plan real
1. **El predicado:** en el plan real del cursor 0dbx7196jdajy aparece `filter(TO_NUMBER("CODIGO_POSTAL")=:B1)` y la variable observada es `:B1 (NUMBER): 30038` (`casos/20261206T183408Z_C07_diagnosticar.txt`).

   La V1 recibe el código postal como NUMBER y la columna es VARCHAR2(5). Para comparar, Oracle convierte la columna y no la variable, así que el índice IX_T6_PED_CP deja de servir y la consulta hace TABLE ACCESS FULL.
2. **V1 frente a V2:**
   - V1: 5 227 lecturas por búsqueda y p95 de 179,1 ms.
   - V2: 95 lecturas y p95 de 1 ms, con INDEX RANGE SCAN (`casos/20261206T183411Z_C07_validar.txt`).

   EXPLAIN PLAN no ejecuta la sentencia y trata `:cp` como texto sin mirar su tipo. Por eso predice `access("CODIGO_POSTAL"=:CP)` con el índice y coste 94 (`casos/20261206T183406Z_C07_entender.txt`). El plan bueno es el que se ejecutó, el de DISPLAY_CURSOR.

## Parte D · C08 · E-Rows frente a A-Rows
1. **Antes del grupo de columnas:** la línea 3 (TABLE ACCESS BY INDEX ROWID BATCHED de CLIENTE, con el filtro de la comunidad) estima 3 clientes y salen 56. Es la primera línea, de dentro afuera, donde E-Rows × Starts se separa de A-Rows (`casos/20261206T183418Z_C08_diagnosticar.txt`). La línea 4 estima bien (50 para 56) y las de encima heredan el error: la línea 1 estima 28 pedidos y salen 599.

   **Después** (`casos/20261206T183420Z_C08_solucionar.txt`): la línea 3 estima 50 (56 reales) y la línea 1, 496 (599 reales).
2. **Por qué multiplicaba mal:** el optimizador supone que CIUDAD y COMUNIDAD son independientes y multiplica las selectividades: 100 000 × 1/2 000 × 1/17 ≈ 2,9 (la estimación independiente que imprime el caso) (`casos/20261206T183416Z_C08_entender.txt`). Pero cada ciudad está en una sola comunidad (MAX_COMUNIDADES_POR_CIUDAD = 1), así que el filtro de comunidad no quita filas.

   El grupo de columnas SYS_STUBJHRJ63BYYQ61EBQAQU2TM_ cuenta las 2 000 combinaciones distintas, y con eso el optimizador estima bien (`casos/20261206T183423Z_C08_observar.txt`).

## Parte E · C12 · Estadísticas obsoletas
1. **Filas:** según las estadísticas, CARRITO tenía 100 filas (analizada a las 18:34:25). En realidad tenía 200 100 (`casos/20261206T183427Z_C12_entender.txt`).

   **Antes:** el plan hacía NESTED LOOPS, con 200K Starts sobre PK_T6_PEDIDO, y 212 278 lecturas lógicas. DBA_TAB_MODIFICATIONS contaba 200 000 inserciones y la marca era STALE = YES (`casos/20261206T183429Z_C12_diagnosticar.txt`).

   **Después** de recoger solo CARRITO con `no_invalidate => FALSE`: el plan hace HASH JOIN, con 5 907 buffers en el plan real (`casos/20261206T183431Z_C12_solucionar.txt`) y 5 925 en validar. Son 36 veces menos, con STALE = NO (`casos/20261206T183433Z_C12_validar.txt`).
2. **Por qué la tarea automática llega tarde:** la tarea `auto optimizer stats collection` está ENABLED, pero solo actúa en la ventana de mantenimiento. La siguiente era la MONDAY_WINDOW del 7 de diciembre a las 22:00, durante 4 h (`casos/20261206T183432Z_C12_observar.txt`). Una carga de madrugada deja todo el día con estadísticas viejas.

   Debe recogerlas el propio proceso que carga, al terminar (GATHER_TABLE_STATS de la tabla en el mismo job, runbook RB-2).

## Parte E · C13 · El ciclo de estadísticas con red
1. **El ciclo, con la vista que comprueba cada paso** (`casos/20261206T183505Z_C13_solucionar.txt` y `casos/20261206T183522Z_C13_observar.txt`):
   - **Recoger como pendientes:** `SET_TABLE_PREFS PUBLISH = FALSE` y recogida con histograma en ESTADO. En DBA_TAB_PENDING_STATS aparece la versión pendiente (18:34:59) junto a la publicada (18:34:34).
   - **Probar en mi sesión:** con `optimizer_use_pending_statistics = TRUE`, EXPLAIN PLAN estima 185 277 pedidos «E», exacto.
   - **Publicar:** PUBLISH_PENDING_STATS y PUBLISH de vuelta a TRUE. DBA_TAB_STATISTICS da STALE = NO.
   - **Restaurar:** DBA_TAB_STATS_HISTORY guarda 3 versiones, con 31 días de retención. Con RESTORE_TABLE_STATS de hace 60 s el histograma vuelve a NONE.
   - **Bloquear:** LOCK_TABLE_STATS, y STATTYPE_LOCKED pasa a ALL.
2. **El error:** `ORA-20005: object statistics are locked (stattype = ALL)` al recoger PEDIDO bloqueada. Si de verdad hace falta recoger, se hace con UNLOCK_TABLE_STATS antes (como hace el caso al final) o con `force => TRUE` en GATHER_TABLE_STATS. Es una decisión consciente y queda documentada.

## Parte E · C14 · El índice invisible
1. **Antes:** 5 265 lecturas y 31,6 ms por apertura para enseñar 2 056 pedidos de 1 000 000 (`casos/20261206T183528Z_C14_entender.txt`).

   **Después** de publicar IX_T6_C14_PEND (estado, canal, fecha_pedido): 118 lecturas y 0,54 ms (`casos/20261206T183546Z_C14_solucionar.txt`).

   Lo creé INVISIBLE (3 206 hojas). Así, EXPLAIN PLAN del resto de sesiones seguía con TABLE ACCESS FULL. Solo en mi sesión, con `optimizer_use_invisible_indexes = TRUE`, el plan real pasó a INDEX RANGE SCAN con 116 buffers. Después lo publiqué con ALTER INDEX ... VISIBLE.
2. **Redo de cambiar el canal de 20 000 pedidos:**
   - Sin mantener el índice: 9 007 KB.
   - Con el índice INVISIBLE: 10 402 KB.
   - Con el índice VISIBLE: 10 402 KB (`casos/20261206T183605Z_C14_observar.txt`).

   Invisible no quiere decir gratis: el optimizador no lo usa, pero cada DML lo mantiene igual que si fuera visible. Aquí cuesta unos 1,4 MB más de redo por cada 20 000 filas.

## Parte F · C17 · INC-604 con AWR, ASH y ADDM
1. **SLI y SLO:** el SLI es la p95 de la búsqueda por código postal en T6.APP_LOG y el SLO es p95 < 20 ms.
   - Antes, con 3 sesiones durante 120 s y la V1: p95 de 352,4 ms y 2 485 búsquedas. Incumple (`casos/20261206T184509Z_C17_entender.txt`).
   - Después, con la misma carga y la V2: p95 de 0,58 ms y 35 557 búsquedas. Cumple (`casos/20261206T184724Z_C17_validar.txt`).
   - Instantáneas AWR: la carga V1 está entre la 11 y la 12, y la V2 entre la 13 y la 14 (`herramientas/20261206T184803Z_t6-awr.txt`).

   Las dos primeras validaciones dieron FALLO en la línea base. En el primer provocar, `t6 base registrar ANTES` no encontró el SQL_ID y no quedó la medida ANTES (`herramientas/20261206T183826Z_t6-base.txt`). Repetí el caso entero, y las cifras de arriba son las de esa repetición.
2. **Lo que dijo cada herramienta** (`casos/20261206T184513Z_C17_diagnosticar.txt`):
   - ASH: quién y en qué. El SQL 0dbx7196jdajy, con 566 muestras ON CPU y 95 en resmgr:cpu quantum.
   - AWR: el mismo SQL es el de más tiempo del intervalo 11 → 12. Tuvo 2 465 ejecuciones, 327,8 s y 5 266 lecturas por ejecución. La fila de arriba es el bucle PL/SQL que lo llama.
   - ADDM: lo cuantificó. DB time de 366 s, AAS de 2,93 y un hallazgo «Top SQL» con el 90,63 % de la actividad. Su recomendación fue pasar SQL Tuning Advisor.
   - Ninguna de las tres podía decirme el porqué. Eso lo dijo el plan real: `filter(TO_NUMBER("CODIGO_POSTAL")=:B1)`.

   El único cambio fue desplegar la V2 (parámetro VARCHAR2): sin índices, sin hints y sin estadísticas. Por ejecución, pasó de 132,97 ms y 5 266 lecturas a 0,29 ms y 94 (`casos/20261206T184726Z_C17_observar.txt`).

## Parte F · C18 · SQL Plan Management
1. **Los tres momentos:**
   - Lunes: plan 1767728868 (INDEX RANGE SCAN de IX_T6_PED_ESTADO), con 188 lecturas y 7,4 ms.
   - Martes: plan 2571571058 (TABLE ACCESS FULL), con 5 228 lecturas y 31,7 ms. El SQL_ID es el mismo, 8hn59jfgw00y7 (`casos/20261206T184753Z_C18_provocar.txt` y `casos/20261206T184754Z_C18_entender.txt`).
   - Con la línea base: SQL_PLAN_0a27u7nan424ba00b9863, cargada con LOAD_PLANS_FROM_AWR de las instantáneas 15 a 16. Vuelve al plan 1767728868, con 190 lecturas y sin tocar las estadísticas del martes, que siguen con ESTADO sin histograma (`casos/20261206T184759Z_C18_validar.txt`).
2. **Lo que hizo la evolución:** el optimizador seguía prefiriendo el recorrido completo. Lo guardó en la historia como SQL_PLAN_0a27u7nan424b95a18d93 (AUTO-CAPTURE, ACC = NO). La tarea de evolución ejecutó los dos planes y lo rechazó por «failed the benefit criterion»: rinde 0,088 veces peor que la línea base (`casos/20261206T184802Z_C18_observar.txt`).

   Queda pendiente la causa: la preferencia METHOD_OPT de PEDIDO es `FOR ALL COLUMNS SIZE 1`, y la recogida nocturna borra el histograma de ESTADO. Hay que cambiarla con red (RB-2, como en C13) para conservar el histograma. SPM solo da tiempo.

## Parte G · Incidente 1 · INC-605
- **Síntoma (con números):** el informe de cestas abandonadas (sesión con `optimizer_adaptive_plans = FALSE`) hacía 197 756 lecturas y 117,9 ms por ejecución. El plan era NESTED LOOPS, con E-Rows 100 en CESTA (`herramientas/20261206T184811Z_t6-plan.txt`). La primera verificación dio FALLO: 100 filas en las estadísticas frente a 186 100 reales, y sin HASH JOIN (`incidentes/20261206T184808Z_INC-605_verificar.txt`).
- **Playbook y pasos seguidos (herramientas y vistas):** PB-3 «el plan cambió» y RB-2.
  - `t6 plan 1zm55dbg20au7`: el plan real con la estimación de 100 filas.
  - `t6 estad CESTA` (`herramientas/20261206T184810Z_t6-estad.txt`): NUM_ROWS 100, STALE = YES, LOCKED = ALL y 186 000 inserciones en DBA_TAB_MODIFICATIONS.
  - Una recogida normal falló con ORA-20005 (`incidentes/20261206T184811Z_INC-605_diagnostico.txt`).
- **Causa raíz:** alguien bloqueó las estadísticas de CESTA cuando la tabla tenía 100 filas. La carga de anoche metió 186 000 más. El proceso de carga no recoge al terminar, y la tarea automática no recoge tablas bloqueadas (además, solo actúa en la ventana nocturna). El optimizador planificaba para 100 cestas.
- **Arreglo aplicado (órdenes exactas) y por qué ese** (`incidentes/20261206T184812Z_INC-605_arreglo.txt`):
  - `EXEC DBMS_STATS.UNLOCK_TABLE_STATS('T6','CESTA')`
  - `EXEC DBMS_STATS.GATHER_TABLE_STATS('T6','CESTA', no_invalidate => FALSE)`

  Es el cambio mínimo: solo la tabla afectada, e invalidando sus cursores para que el informe se rehaga ya. Queda con 186 100 filas y STALE = NO. No la vuelvo a bloquear: la tabla crece con cada carga, y unas estadísticas bloqueadas solo tienen sentido si son representativas del volumen habitual.
- **Verificación (archivo de evidencia con todo OK):** `incidentes/20261206T184814Z_INC-605_verificar.txt`. Estadísticas con 186 100 filas frente a 186 100 reales, y el informe une con HASH JOIN.
- **Prevención (qué evitaría que se repita):**
  - El job de carga de CESTA termina con GATHER_TABLE_STATS (RB-2). Si se quiere bloquear, solo después de recoger con el volumen real.
  - Añadir a la revisión de turno las tablas con STATTYPE_LOCKED y STALE_STATS = YES.

## Parte G · Incidente 2 · INC-607
- **Síntoma (con números):** el historial del cliente 4492, ejecutado como T6_APP, hacía 6 173 lecturas y 75,3 ms por ejecución, con TABLE ACCESS FULL. Esto con un índice IX_T6_PED_CLIENTE VALID y VISIBLE (`herramientas/20261206T184822Z_t6-plan.txt` y `incidentes/20261206T184820Z_INC-607_verificar.txt`).
- **Playbook y pasos seguidos (herramientas y vistas):** PB-3 y RB-4.
  - `t6 plan 1d7bj2bmw7j1c`: el cursor usaba la línea base SQL_PLAN_6jv11k80dz3z995a18d93.
  - `t6 spm lista inc607` (`herramientas/20261206T184821Z_t6-spm.txt`): el handle SQL_68ec219200df8fe9 tenía un plan ACCEPTED y FIXED = YES, de origen MANUAL-LOAD-FROM-CURSOR-CACHE.
  - `t6 indices PEDIDO`: el índice estaba sano.
  - Diagnóstico completo en `incidentes/20261206T184822Z_INC-607_diagnostico.txt`.
- **Causa raíz:** alguien cargó en SPM un plan de recorrido completo y lo marcó FIXED. Salió de una copia de la sentencia con `/*+ FULL(p) */`. Con una línea base fija, el optimizador está obligado a usar ese plan aunque el índice sea mucho mejor. Por eso un índice «perfecto» no bastaba: el problema no estaba en el índice, sino en qué planes podía usar el optimizador.
- **Arreglo aplicado (órdenes exactas) y por qué ese** (`incidentes/20261206T184822Z_INC-607_arreglo.txt`):
  - `DBMS_SPM.DROP_SQL_PLAN_BASELINE(sql_handle => ...)` sobre la línea base FIXED del historial.
  - `ALTER SYSTEM FLUSH SHARED_POOL` para que el cursor se analice de nuevo.

  No queda ninguna línea base, y el optimizador vuelve a decidir con estadísticas e índice. Es la vuelta atrás que da RB-4, sin tocar índices ni estadísticas.
- **Verificación (archivo de evidencia con todo OK):** `incidentes/20261206T184824Z_INC-607_verificar.txt`. Ninguna línea base FIXED activa, el historial usa el índice de ID_CLIENTE y hace 656 lecturas de media en 3 ejecuciones (incluido el primer análisis), frente a 6 173.
- **Prevención (qué evitaría que se repita):**
  - No usar `fixed => 'YES'`. Cargar líneas base solo desde planes probados, como en C18 con RB-4, y dejar que la evolución decida.
  - Revisar DBA_SQL_PLAN_BASELINES con FIXED = YES en la lista de turno.
  - Registrar cada línea base como un cambio, con autor y motivo.

## Parte G · Incidente 3 · INC-609
- **Síntoma (con números):** el informe de ventas por cliente, como T6_APP, se desbordaba a TEMP.
  - El SORT terminó en 18 pasadas (multipass). Necesitaba 2 439 KB y solo usó 74 KB, con 3 MB en TEMP (`incidentes/20261206T184918Z_INC-609_diagnostico.txt`).
  - La primera verificación tardó unos 50 s y dio FALLO: política MANUAL y una ejecución con varias pasadas (`incidentes/20261206T184917Z_INC-609_verificar.txt`).
- **Playbook y pasos seguidos (herramientas y vistas):** PB-4.
  - `t6 memoria` (`herramientas/20261206T184918Z_t6-memoria.txt`): `pga_aggregate_target` de 512 MB, con el asesor al 100 % de acierto en ese tamaño. La PGA de la instancia sobra.
  - V$SQL_WORKAREA: las áreas del informe tenían POLICY = MANUAL.
  - DBA_TRIGGERS: encontré el disparador LOGON `T6.TRG_SESION_APLICACION`.
- **Causa raíz:** un disparador de inicio de sesión «heredado de 2019» ponía cada sesión de T6_APP en `workarea_size_policy = MANUAL`, con `sort_area_size` de 80 KB y `hash_area_size` de 160 KB. Subir `pga_aggregate_target` no habría servido de nada: las sesiones en MANUAL no usan la PGA automática.
- **Arreglo aplicado (órdenes exactas) y por qué ese:** `DROP TRIGGER t6.trg_sesion_aplicacion;` (`incidentes/20261206T184919Z_INC-609_arreglo.txt`). Se quita lo que limita la memoria, en vez de dar más memoria que nadie puede usar. Cada sesión nueva vuelve a la política AUTO de la instancia.
- **Verificación (archivo de evidencia con todo OK):** `incidentes/20261206T184923Z_INC-609_verificar.txt`. Una sesión nueva de T6_APP trabaja con AUTO, el informe hace 0 pasadas a TEMP y no queda ningún disparador de logon que cambie la memoria.
- **Prevención (qué evitaría que se repita):**
  - Inventariar los disparadores LOGON y los ALTER SESSION de las cuentas de aplicación en la lista de turno.
  - Cualquier cambio de memoria por sesión pasa por gestión de cambios.
  - Ante «escribe en TEMP», mirar primero la política de la sesión (V$SES_OPTIMIZER_ENV, PB-4 paso 2) antes de tocar la PGA.

## Parte H · Reflexión
1. **El cambio de más mejora por menos riesgo:** pasar la variable con el tipo de la columna (la V2 de C07 y C17). Fue un único cambio en la aplicación, sin tocar índices, estadísticas ni parámetros, y se puede volver atrás desplegando la V1.
   - Con la misma carga, la p95 bajó de 352,4 ms a 0,58 ms y las búsquedas atendidas pasaron de 2 485 a 35 557 (`casos/20261206T184724Z_C17_validar.txt`).
   - Las lecturas por ejecución bajaron de 5 266 a 94 (`casos/20261206T184726Z_C17_observar.txt`).

   Muy cerca queda quitar el disparador heredado de C04: el informe pasó de 23 780 ms a 1 200 ms, con un DROP TRIGGER y sin efectos sobre nadie más.
2. **Casos sin ★:** no he hecho ninguno en esta entrega. Para preparar el 1Z0-182 haré C10 (bind peeking y Adaptive Cursor Sharing) y C21 (SQL Tuning Advisor). C17 me ha enseñado que ADDM recomendó el asesor cuando la causa real era el tipo de dato, y quiero ver qué propone exactamente.
