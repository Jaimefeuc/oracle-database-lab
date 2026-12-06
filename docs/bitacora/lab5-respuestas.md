# Lab 5 — Oracle DBA Workflow II: respuestas

**Alumno:** Jaime Ferrer (`Jaimefeuc`) · **Issue:** #8 · **Branch:** `chore/8-oracle-dba-workflow-ii`
**Entorno:** Oracle AI Database 26ai Free 23.26.4 en Docker (`oralab-26ai`, volumen `oralab-26ai-data`) sobre WSL2 Ubuntu 24.04.

Todas las cifras son de mi ejecución. La evidencia está en `docs/bitacora/lab5/evidencia/` y cito cada archivo por su nombre (sin la marca de tiempo cuando no hay ambigüedad).

## Diferencias de mi entorno respecto al enunciado

- **Mi Lab 4 siguió la versión del enunciado que nos dieron**, que termina en `scripts/lab4/10-verificacion-final.sh` (no en `16-`). La comprobación A.1 la hice con ese script: `00-verificacion-lab4.script.log` → "RESULTADO: TODO OK. Lab 4 listo para entregar".
- **Permiso de C##OPS_RO sobre el alert log.** El runbook de salud (15) y la verificación final (16) leen `v$diag_alert_ext` con la cuenta de solo lectura, y esa vista no entra en `SELECT_CATALOG_ROLE`. Mi Lab 4 no incluía ese `GRANT`, así que lo añadí como prerrequisito en la Parte A (`scripts/lab5/00-prerrequisito-ops-ro.sql`, evidencia `00-prerrequisito-ops-ro.script.log`: `C##OPS_RO V_$DIAG_ALERT_EXT SELECT YES`). La cuenta sigue siendo de solo lectura.
- **La base ya estaba en ARCHIVELOG** desde el Lab 3 (la imagen 23.26.4 la crea así), pero **sin FRA**: el redo archivado iba al destino por defecto, `$ORACLE_HOME/dbs/arch1_*.dbf`, que en esta imagen es un enlace al volumen. En la Parte L el script detectó el modo ("La base ya está en ARCHIVELOG: no hace falta reiniciar") y solo configuró la FRA. Desde ese momento los archivados van a la FRA con nombres OMF (`o1_mf_1_14_*.arc`), como se ve en `11-activar-archivelog.script.log`, donde conviven los dos formatos.
- **Mis grupos de redo son de 200 MB**, no de 20 MB como en el enunciado (`10-redo.script.log`). Por eso tengo muchos menos cambios de log: 9 en la hora de más carga.
- **Acentos en la evidencia.** SQL*Plus dentro del contenedor muestra `??` en lugar de las letras acentuadas de los literales (`l??gicas`). Es solo la codificación de la sesión (NLS_LANG): los datos no cambian.

---

## Parte A — Punto de partida

La copia en frío `backups/20261206T155422Z_lab4-final` (551 MB) se hizo con `SHUTDOWN IMMEDIATE` (`00-backup-lab4.script.log`, pasos 4 a 8) y la base volvió a `READWRITE/READWRITE` en 20 s.

## Parte B — Banco TiendaSur

**Reto: bfr de PEDIDO contado bloque a bloque** (`01-reto-bfr.script.log`). Con `DBMS_ROWID.ROWID_BLOCK_NUMBER(ROWID, 'BIGFILE')` (el tablespace es BIGFILE, así que el número de bloque se interpreta en ese modo):

| Tabla | NUM_ROWS / BLOCKS | Bloques con filas | Mín. | Media | Máx. |
|---|---|---|---|---|---|
| PEDIDO | 1 000 000 / 5 320 = **188** | 5 220 | 2 | **191,6** | 200 |
| CLIENTE | 100 000 / 1 517 = **65,9** | 1 477 | 22 | **67,7** | 71 |

No todos los bloques tienen las mismas filas por tres motivos:

1. **Las filas no miden lo mismo.** En PEDIDO los datos ocupan entre 21 y 26 bytes (media 25,7, sección 5). En los primeros pedidos, `id_pedido` e `importe` tienen menos dígitos, así que caben más filas: los bloques con 197 o 200 filas son los del principio.
2. **El último bloque se queda a medias.** Ese es el mínimo de 2 filas en PEDIDO.
3. **`BLOCKS` cuenta también bloques sin filas** (cabeceras y bitmaps de ASSM, y bloques por debajo de la marca de agua). Por eso `NUM_ROWS/BLOCKS` (188) sale menor que la media real por bloque con filas (191,6).

El reparto real se concentra en 191 y 192 filas (2 301 y 2 867 bloques, sección 4).

## Parte C — Anatomía de un índice

**Reto: calcula antes de medir** (`02-reto-ux-cli-email.script.log` y `02-reto-grafico-*.script.log`).

1. **Cálculo a mano.** Con 30 bytes por entrada salen ⌊8000·0,9/30⌋ = 240 entradas por hoja, ⌈100 000/240⌉ = 417 hojas y una altura de 1 + ⌈log₅₄₃ 417⌉ = **2**.
2. **Medida.** INDEX_STATS da **altura 3, 501 hojas, 3 ramas, 200 entradas por hoja y 35,9 bytes por entrada**. Mi cálculo falló en dos supuestos:
   - Cada entrada mide 36 bytes, no 30: el e-mail (`clienteN@tiendasur.es`, 26 bytes de media) más el ROWID y la cabecera.
   - El fan-out de una rama depende del tamaño de la clave. Las ramas de UX_CLI_EMAIL guardan prefijos de e-mail, mucho más largos que los números de `id_cliente`, así que caben bastantes menos de 543 hijos por rama. Con 501 hojas ya no basta una raíz: hacen falta 3 ramas y una raíz, es decir, altura 3.
   - PK_CLIENTE, con el mismo número de entradas, tiene **altura 2, 187 hojas, 535 entradas por hoja y 14,9 bytes por entrada**: una clave numérica pequeña cabe casi tres veces más por hoja.
3. **Por qué los mapas son distintos.**
   - **PK_CLIENTE** tiene 99,6 % de ocupación (186 hojas al 90-99 % y la última a medias). Las claves llegaron en orden creciente durante la carga, así que Oracle hizo divisiones 90/10 y dejó cada hoja llena.
   - **UX_CLI_EMAIL** tiene 89,6 % de ocupación (500 hojas al 80-89 %). Se creó con `CREATE INDEX` sobre la tabla ya cargada: Oracle ordena todas las claves y llena cada hoja hasta dejar el PCTFREE 10.
   - El orden del e-mail no sigue al `id_cliente` (sección 4: `cliente100000@` < `cliente1000@` < `cliente100@`…). Si ese índice se hubiera mantenido fila a fila durante la carga, se habría llenado al azar, con divisiones 50/50.

## Parte D — Tipos de índice

**Reto: Q9 cubriente** (`03-reto-q9.script.log`). Q9 lee hoy **5 lecturas lógicas** (bajada por IX_PED_FECHA en orden descendente y 20 filas que están en el mismo bloque de tabla por el buen CF). Para cubrir `SELECT *`, el índice tendría que copiar las 7 columnas: pasaría de **22 MB a unos 42 MB**, lo mismo que la tabla. **Decisión: no lo haría cubriente.** Ahorraría como mucho 1 o 2 lecturas de 5 a cambio de duplicar el tamaño del índice y encarecer cada INSERT.

## Parte E — Factor de agrupamiento y punto de equilibrio

**Reto: dibuja tu curva** (datos de la sección 3 de `04-agrupamiento-equilibrio.script.log`):

![Curva del punto de equilibrio](lab5/lab5-curva-equilibrio.png)

Los tres puntos no coinciden porque miden cosas distintas:

- **El índice con CF malo (IX_PED_CLIENTE) cruza la tabla entre el 0,5 y el 1 %** (4 875 frente a 5 232 lecturas al 0,5 %; 9 920 al 1 %). Es justo lo que predice 1/bfr = 0,53 %: cada fila cuesta una lectura de tabla.
- **El índice con CF bueno (IX_PED_FECHA) no cruza hasta cerca del 66 %**: lee unas k/bfr hojas y bloques, no una lectura por fila.
- **El optimizador cambia antes, entre el 0,1 y el 0,2 %**: en su coste pesa más la lectura aleatoria que la secuencial (multibloque). Con c_sec/c_aleat = 1/5 la fórmula da 0,11 %, que es donde decide él.

## Parte F — Sargabilidad

**Reto: revisión de código** (`05-reto-revision.script.log`). El comentario que dejaría en el PR del compañero:

> **issue (blocking):** `WHERE SUBSTR(telefono, 1, 3) = '600' OR UPPER(apellidos) = 'GIL'` rompe tres reglas: función sobre `telefono` (regla 1), función sobre `apellidos` (regla 1) y un OR cuyas ramas no pueden usar índice (regla 5). Resultado medido: TABLE ACCESS FULL, **1 487 lecturas lógicas**.
> Además hay un **error funcional**: `apellidos` guarda los dos apellidos (`'Martínez Gil'`), así que `UPPER(apellidos) = 'GIL'` no devuelve ninguna fila (**0**). "Gil" solo aparece como segundo apellido (**6 121** clientes) y nunca como primero (**0**).
> **suggestion:** `WHERE telefono LIKE '600%' OR apellidos = 'Gil'` (columnas desnudas; el dato ya se guarda con mayúscula inicial). Con un índice en cada columna, Oracle hace BITMAP OR: **722 lecturas** (−51 %), 981 filas. La versión `UNION ALL … AND LNNVL(...)` lee 987.
> **question:** ¿el panel busca el primer apellido o cualquiera de los dos? Si es cualquiera, hace falta otra estructura (columna con el segundo apellido o Oracle Text). Y antes de añadir dos índices a CLIENTE, ¿cuántas veces por segundo se ejecuta esta consulta? Ningún índice es gratis.

## Parte G — Protocolo de diseño y V005

Coste de escribir, en bloques modificados por fila (`06-indices.script.log`):

| Escenario | Índices en PEDIDO | INSERT | UPDATE estado | UPDATE importe | DELETE |
|---|---|---|---|---|---|
| Hoy (heredado) | 4 | **10,2** | 2 | 6 | 10,1 |
| Propuesta del compañero | 9 | **20,2** | 6 | 6 | 20,1 |
| V005 | 5 | **12,3** | 8,1 | 6 | 10,1 |

> El commit de la Parte G quedó solo con `Refs #8`, sin la línea de cifras que trae el ejemplo del enunciado (el script que lo generaba no supo leer el formato de la evidencia). Las cifras son estas: **INSERT 10,2 → 12,3 bloques por fila con V005; 20,2 con la propuesta del compañero.**

**Reto: defiende tu propio índice (V006, no fusionado).**

- **Consulta elegida:** Q10, informes por canal (`WHERE canal = 'T'`).
- **Necesidad.** La ejecuta el equipo de negocio unas pocas veces al día.
- **Viabilidad.** `canal` tiene 3 valores; 'T' es el 10 % de los pedidos (≈100 000 filas), 20 veces por encima del punto de equilibrio con CF malo (0,53 %). El índice leería unas 100 000 lecturas frente a las 5 232 del recorrido completo.
- **Escritura.** Sumaría ≈ 2 bloques por INSERT (de 12,3 a ≈ 14,3) y por cada UPDATE de canal.
- **Redundancia.** No duplica a ningún otro índice.
- **Conclusión: no compensa.** Lo documento aquí y no abro el PR. Si el informe fuera crítico, la solución sería otra: una vista materializada o un bitmap en un almacén de datos aparte, no un B-tree en la tabla OLTP.

## Parte H — Divisiones de hoja y patrón cola

El reto "diagnostica sin ver el script" depende de un índice que crea el profesor. Queda pendiente: cuando exista, el diagnóstico irá como comentario en el Issue #8, con `grafico-indice.sh` e INDEX_STATS antes y después.

## Parte I — SCN y checkpoints

**Reto: el MTTR bajo carga** (`08-reto-mttr.script.log`). Tras un checkpoint, `v$instance_recovery` daba ACTUAL_REDO_BLKS = 410 789 y RECOVERY_ESTIMATED_IOS = 3. Tras el UPDATE de 20 000 filas sin checkpoint: **426 919 bloques de redo (+16 130, unos 7,9 MB) y 588 E/S estimadas (+585)**. ESTIMATED_MTTR siguió en 25 s porque la mejora es menor que su resolución. Cuanto más redo hay por encima del último checkpoint, más bloques hay que leer y rehacer al arrancar: el tiempo de recuperación crece con el redo pendiente. Por eso FAST_START_MTTR_TARGET (aquí 0, sin objetivo) adelanta los checkpoints incrementales.

## Parte K — Redo log

**Reto: dimensiona el redo de TiendaSur** (`10-reto-redo.script.log` y bloque 6 del runbook). Con grupos de **200 MB**, la hora 15 UTC (carga de V004 a las 15:57) tuvo **3 cambios de log**. El trabajo de las Partes B a H sumó 3 + 9 = 12 cambios, unos 2,4 GB de redo. Para que esa carga produzca como mucho 4 cambios, cada grupo debería tener unos 600 MB; propongo **1 GB** para dejar margen. Comandos (sin ejecutar):

```sql
ALTER DATABASE ADD LOGFILE GROUP 4 ('/opt/oracle/oradata/FREE/redo04.log', '/opt/oracle/oradata/FREE/redo04b.log') SIZE 1G;
ALTER DATABASE ADD LOGFILE GROUP 5 ('/opt/oracle/oradata/FREE/redo05.log', '/opt/oracle/oradata/FREE/redo05b.log') SIZE 1G;
ALTER DATABASE ADD LOGFILE GROUP 6 ('/opt/oracle/oradata/FREE/redo06.log', '/opt/oracle/oradata/FREE/redo06b.log') SIZE 1G;
ALTER SYSTEM SWITCH LOGFILE;            -- repetir hasta que CURRENT esté en el grupo 4, 5 o 6
ALTER SYSTEM CHECKPOINT;                -- los grupos 1-3 pasan de ACTIVE a INACTIVE
ALTER SYSTEM ARCHIVE LOG ALL;           -- y quedan archivados
SELECT group#, status, archived FROM v$log;   -- comprobar: 1, 2 y 3 INACTIVE y archivados
ALTER DATABASE DROP LOGFILE GROUP 1;
ALTER DATABASE DROP LOGFILE GROUP 2;
ALTER DATABASE DROP LOGFILE GROUP 3;
-- después, borrar redo01*.log, redo02*.log y redo03*.log del sistema de archivos (Oracle no los borra si no son OMF)
```

## Parte M — Undo

**Reto: el coste de un DELETE en tu FRA** (`12-reto-fra.script.log`). La FRA pasó de **27 956 736** a **52 611 072** bytes: **+24 076 KB**. Repetir 12-undo-y-redo generó 3 704 + 331 + 5 440 + 2 470 + 6 621 + 4 701 = **23 267 KB** de redo (operaciones y sus ROLLBACK). La FRA creció un 3,5 % más porque el archivado copia **todo** el redo de la instancia en ese intervalo: el trabajo de fondo (MMON, jobs, la limpieza de bloques) y la cabecera de cada archivado, no solo mi sesión. Lo importante: **el DELETE y su ROLLBACK (≈ 11 MB) son casi la mitad**. Una purga masiva cuesta en la FRA aunque se deshaga.

## Parte O — Game day (simulacros de fallo)

| Simulacro | Fallo | Recuperación | RTO medido | RPO real |
|---|---|---|---|---|
| A | SHUTDOWN ABORT (corte de luz) | Recuperación de instancia automática (SMON) | ≈ 15 s (el simulacro entero duró 17 s, de 17:14:30 a 17:14:47) | **0**: la 102 confirmada sobrevivió y la 103 no confirmada se deshizo |
| B | Pérdida de control03.ctl | Copiar control01.ctl sobre la perdida, MOUNT y OPEN | ≈ 15 s (el simulacro entero, 17 s) | **0** |
| C | DROP TABLE aca_matriculas PURGE | Restauración completa de la copia lab5-pre-simulacro (1,3 GB) | **295 s** | Todo lo hecho desde la copia (4 s aquí; horas con una copia nocturna) |
| D | Borrado de academia01.dbf (archivo 16) | RMAN: RESTORE + RECOVER del archivo + ONLINE + OPEN de la PDB | **30 s** (31 s desde el fallo) | **0**: la 104 cambiada tras la copia volvió con el redo archivado |

**Retrospectiva sin culpables:**
- **Qué fue bien.** Los cuatro simulacros terminaron con la base abierta y los datos de control correctos (`16-verificacion-final.sh`: 101, 102 y 104 en ACTIVO, 60 000 matrículas, copia RMAN completada). La multiplexación convirtió la pérdida de un control file en un incidente de segundos.
- **Qué me sorprendió.**
  1. En el simulacro D, **Oracle cerró FREEPDB1 entera** al detectar el fallo (ORA-63999). El script recibió ORA-01089 al intentar dejar el archivo OFFLINE y tuvo que reparar con la PDB montada, así que durante esos 30 s estuvo caída toda la PDB, no solo TBS_ACADEMIA.
  2. El RTO del simulacro C (295 s) es **10 veces el del D** para un problema menor (una tabla frente a un archivo).
  3. Tras la reapertura aparecieron dos ORA-01113 sobre otro datafile que Oracle resolvió solo.
- **Qué cambiaría.**
  1. Para errores humanos sobre una tabla, usar `RMAN RECOVER TABLE … UNTIL TIME` en lugar de restaurar la base entera: RPO 0 para el resto de tablas y sin parar el servicio.
  2. Activar `CONFIGURE CONTROLFILE AUTOBACKUP ON` (ya se generó un autobackup en el simulacro D) y programar copias RMAN diarias. El bloque 7 del runbook solo tiene una copia de un tablespace.
  3. Añadir al runbook de pérdida de datafile el camino "la PDB ya está cerrada", que es el que ocurrió en la práctica (ya está en `docs/runbooks/perdida-datafile.md`, camino B).

**Reto: runbook del simulacro D** → `docs/runbooks/perdida-datafile.md`.

## Parte P — Runbook de salud y verificación final

`15-healthcheck.spool.log` (con C##OPS_RO):
- Instancia abierta desde las 16:24 (UTC), READ WRITE · ARCHIVELOG.
- FRA al 2,3 % (95 de 4 096 MB), 3 control files y 0 grupos con un solo miembro.
- Una copia RMAN COMPLETED de 38 MB.
- 0 errores ORA-01555.

`16-verificacion-final.script.log`: **"RESULTADO: TODO OK. Lab 5 listo para entregar."**

**Punto de control.** La clasificación de los ORA- del bloque 5 está en la pregunta 22.
- **Los 17 cambios de log de la hora 16 (UTC)** se deben al trabajo de las Partes D a O (V005, el banco de divisiones de hoja, los UPDATE de 20 000 filas y los `SWITCH LOGFILE` / `ARCHIVE LOG CURRENT` explícitos de las Partes K, L, M y O), con grupos de 200 MB. En producción, 17 cambios por hora (uno cada 3,5 minutos) indicarían que los grupos se quedan pequeños: checkpoints demasiado frecuentes y riesgo de esperas por archivado. La regla habitual es un cambio cada 15-20 minutos.
- **Si el bloque 7 saliera vacío en producción:** hoy mismo haría una copia completa (`BACKUP DATABASE PLUS ARCHIVELOG`), comprobaría que se puede restaurar (`RESTORE DATABASE VALIDATE`), activaría el autobackup del control file y programaría la copia diaria. Sin copias, la única recuperación posible ante la pérdida de un datafile sería la última copia en frío.

**Reto: un umbral que dispare una alerta** (`scripts/lab5/15-reto-alerta.sql`, `15-reto-alerta.script.log`). Una consulta con cuatro ramas UNION ALL que solo devuelve filas cuando hay que despertar a alguien:
- FRA por encima del 85 %;
- ninguna copia RMAN COMPLETED en 24 h;
- un grupo de redo sin archivar que no es CURRENT (el archivador está parado);
- algún ORA-01555 en 24 h.

En mi base sana devolvió **"0 rows selected"**. Conectada a un sistema de alertas, cada fila sería un aviso con su motivo.

---

## Preguntas de comprobación

### 8.1 Punto de partida y banco de medida (A, B)

**1. Paso 6 de la copia lab4-final frente a la de lab3-final.**
Las dos dicen "ninguno: el volumen contiene toda la base de datos". En mi entorno el paso 6 no muestra la diferencia porque `$ORACLE_HOME/dbs` es un enlace al volumen (`dbconfig/FREE/dbs`). La diferencia está en el inventario (paso 2):
- **Lab 3:** los datafiles de negocio estaban en `/opt/oracle/product/26ai/dbhomeFree/dbs/academia01.dbf`… (`00-backup-lab3.script.log` del Lab 4), una carpeta del software, dentro del volumen solo por casualidad, por ese enlace.
- **Lab 4 final:** están en `/opt/oracle/oradata/FREE/FREEPDB1/academia01.dbf`, `clinica01.dbf`, `retail01.dbf`, `logistica01.dbf` y `fintech01.dbf` (`00-backup-lab4.script.log`, pasos 2 y 3: todos "dentro").

Demuestra que la reubicación del Lab 4 dejó la base entera en la ruta estándar del volumen: si la imagen cambiara el enlace, la copia seguiría siendo completa.

**2. bfr de CLIENTE y PEDIDO** (`01-perfil-tiendasur.script.log`).
- CLIENTE: r = 100 000, b = 1 517, R = 102 bytes → **bfr = 66**.
- PEDIDO: r = 1 000 000, b = 5 320, R = 32 bytes → **bfr = 188**.

A mano, con (8 192 − 100)·0,9/R: 71 y 227 (`01-reto-bfr`). La diferencia con lo medido es el espacio de cabecera de bloque y de fila que esa fórmula simplifica.

PEDIDO cabe casi el triple porque su fila es tres veces más corta: 32 frente a 102 bytes. CLIENTE lleva cadenas (e-mail, nombre, apellidos, ciudad, teléfono); PEDIDO solo números, una fecha y tres códigos cortos. El bfr es inversamente proporcional a R.

**3. ¿Por qué se ejecuta cada sentencia dos veces y se mide la segunda?** (cabecera de `01-herramienta-medir.sql` y sección 3 de `02-anatomia-indice`)
La primera ejecución arrastra trabajo que no es de la consulta:
- análisis sintáctico duro (hard parse);
- lecturas físicas para subir bloques a la caché;
- limpieza diferida de bloques recién cargados (delayed block cleanout).

La segunda mide el estado estable, en caliente, y por eso es comparable entre pruebas. En mi prueba del banco: `prueba_pk lecturas lógicas = 4 físicas = 0`.

### 8.1.1 Anatomía y tipos de índice (C, D)

**4. IX_PED_CLIENTE** (`02-anatomia-indice.script.log`, sección 2): **altura 3, 2 216 hojas, 6 ramas** y 451 entradas por hoja (máximo 503: llenado del 90 %).
- Fan-out real = (2 216 + 6 − 1)/6 = **370**; máximo = 8 028/14,8 = **543**.
- Con mil millones de filas: 2 208 969 hojas → 1 + ⌈log₅₄₃ 2 208 969⌉ = **altura 4** (5 lecturas para una fila). Con cien mil millones, altura 5.

**5. ROWID en la hoja de PK_CLIENTE** (`02-volcado-indice.trc.txt`, `row#0[1200] … data:(6): 00 00 03 1b 00 00`, clave `c1 02` = 1).
Los 6 bytes son:
- **4 bytes de bloque**: `00 00 03 1b` = 0x31B = **795**;
- **2 bytes de ranura**: `00 00` = **fila 0**.

La comprobación de la sección 4 lo confirma: cliente 1 → BLOQUE 795, RANURA 0. **No aparece el número de archivo** por dos motivos: el índice es de una sola tabla (no hace falta el número de objeto) y `tbs_tiendasur` es **BIGFILE**, con un único datafile, así que en el ROWID los bits del archivo se usan también para el bloque.

**6. Tres pruebas de la Parte D** (`03-tipos-indice.script.log`):
- **Único frente a nada (Q13):** 1 486 → **3** lecturas. El índice único baja 2 niveles y lee 1 bloque de tabla, en vez de recorrer los 1 486 bloques de CLIENTE. Además la base impide el duplicado: ORA-00001 con `UX_CLI_DNI`.
- **Compuesto y cubriente (Q7):** IX_PED_CLIENTE **15** → (id_cliente, fecha) **7** → cubriente **3**. Con el compuesto, las filas salen ya ordenadas por fecha y desaparece el SORT. El cubriente no toca la tabla: solo `INDEX RANGE SCAN DESCENDING`.
- **Bitmap (Q14):** 4 073 → **528**. El `BITMAP AND` de cuatro mapas de bits combina los filtros antes de ir a la tabla, y cada bitmap ocupa una fracción del B-tree equivalente (región: 114 hojas frente a 1 954).

### 8.1.2 Agrupamiento, equilibrio y sargabilidad (E, F)

**7. CF de IX_PED_FECHA frente a IX_PED_CLIENTE** (`04-agrupamiento-equilibrio.script.log`).
- **IX_PED_FECHA: CF = 5 220** (≈ los 5 320 bloques). Los pedidos se cargaron en orden de fecha, así que al recorrer el índice las filas vecinas están en el mismo bloque.
- **IX_PED_CLIENTE: CF = 999 041** (≈ el millón de filas). `id_cliente` se repartió al azar, así que cada entrada salta a otro bloque.

El cálculo a mano (sección 2) coincide exactamente. **Un REBUILD no lo arreglaría**: el CF es una propiedad del orden de la tabla. Habría que reordenarla (`MOVE` con `ORDER BY`, o una IOT o clúster por `id_cliente`), y eso estropearía el CF de la fecha.

**8. ¿A partir de qué porcentaje deja de compensar cada índice?** (gráfico de la Parte E)
- **CF malo:** entre el 0,5 % (4 875 < 5 232) y el 1 % (9 920 > 5 232), unos **0,54 %**. Coincide con la fórmula de la Unidad 3 en lecturas lógicas, k/r < 1/bfr = 1/188 = **0,53 %**.
- **CF bueno:** hasta cerca del **66 %**; al 50 % lee 3 938 y al 100 % 7 875.
- **El optimizador** cambia a recorrido completo entre el **0,1 y el 0,2 %**, cerca del 0,11 % que da la fórmula con c_sec/c_aleat = 1/5: valora más la lectura secuencial de disco que la aleatoria.

**9. ¿Por qué Q4b ('Gonz%') usa el índice y lee más que un recorrido completo?** (`05-sargabilidad.script.log`)
Q4b usa IX_CLI_APELLIDOS y lee **2 024** lecturas lógicas para 2 056 filas. El recorrido completo de CLIENTE cuesta **1 486-1 523**. `LIKE 'Gonz%'` es un rango sargable, pero devuelve el 2,1 % de los clientes y `apellidos` no sigue el orden físico de la tabla: el CF es malo y cada fila es casi una lectura de bloque distinta. El 2,1 % está muy por encima de 1/bfr = 1/66 ≈ 1,5 % para CLIENTE, así que el índice pierde aunque se pueda usar. Sargable no significa que compense.

### 8.1.3 Coste de escritura y mantenimiento (G, H)

**10. Bloques por INSERT con 4, 9 y 5 índices** (`06-indices.script.log`): **10,2 · 20,2 · 12,3**. Cada índice suma unos 2 bloques (la hoja y su undo) a los ≈ 2 de la tabla. De la propuesta del compañero rechacé:
- **IX_PED_CANAL e IX_PED_ESTADO** por viabilidad: 3 y 4 valores (33 % y 25 % por valor), muy por encima del 0,5 %. Además IX_PED_CANAL tuvo **0 usos** con MONITORING USAGE. Para 'P' basta el índice parcial IX_PED_PENDIENTES (54 hojas frente a 2 933).
- **IX_PED_FEC_CLI** por necesidad: **0 usos** en la carga habitual. Además deja redundante a IX_PED_FECHA (pregunta 4).
- **IX_PED_CLI_FEC**: lo sustituye IX_PED_CLI_FEC_CUB, que cubre Q7 sin tocar la tabla (3 lecturas frente a 7 en la Parte D).
- **Me quedé con IX_PED_CP** (sí se usó: Q3 106 lecturas frente a 5 232; 0,009 % por valor).
- **Retiré IX_PED_IMPORTE e IX_PED_CLIENTE**: el primero por 0 usos (probado antes como INVISIBLE: Q2 sigue en 334 lecturas sin él) y el segundo por redundante con el cubriente.

Resultado: con V005, el INSERT cuesta 12,3 en vez de 20,2, y las consultas frecuentes van igual o mejor.

**11. 50/50, 90/10 y cola con mis gráficos** (`07a-grafico-*`, `07b-grafico-IX_COLA-antes`):
- **50/50 (IX_AZAR, claves al azar):** 596 hojas, 75,4 % de ocupación. El histograma está repartido del 40 al 99 % y el mapa es irregular (`[==-====-==#===------===…]`). Hubo 595 divisiones, **ninguna 90/10**: cada división deja dos hojas a medias que se van llenando. La teoría da un equilibrio cerca del 69 % (ln 2).
- **90/10 (IX_CRECIENTE, secuencia):** 399 hojas, 99,9 % (398 hojas al 90-99 %), mapa todo `#`. Las **398 divisiones fueron 90/10**: al llenarse la hoja de la derecha se abre una nueva y la vieja queda llena.
- **Cola (IX_COLA):** 425 hojas con solo el 47,1 % de ocupación viva. **224 hojas vacías** a la izquierda y 199 llenas a la derecha: `[                                =###############################]`. INDEX_STATS: 70 497 entradas borradas (41 %). "Dame el siguiente mensaje" lee **226** lecturas en vez de 2.

**12. Remedio para el patrón cola en producción, en horario de servicio.**
**COALESCE.** En mi medida (`07c-remedios.script.log`) bajó de 425 a **201 hojas**, de 70 497 a **0 borradas** y de **226 a 2 lecturas**, en línea y sin bloquear la tabla. No devuelve espacio al tablespace (sigue en 4 MB), pero la cola volverá a crecer, así que ese espacio se reutilizará.
- SHRINK SPACE además devuelve el espacio (1,69 MB). Tiene sentido si la cola no va a volver a crecer.
- REBUILD ONLINE necesita el doble de espacio y genera mucho redo para el mismo resultado (2 lecturas).

La cura de fondo es de diseño: particionar por fecha y vaciar particiones enteras.

### 8.1.4 SCN, control files, redo y FRA (I a L)

**13. ¿Qué compara Oracle al abrir?** (`08-scn-checkpoint.script.log`)
El **SCN de checkpoint de cada datafile según el control file** (`v$datafile.checkpoint_change#`) con el **de la cabecera del propio archivo** (`v$datafile_header.checkpoint_change#`). En mi base estaban sincronizados: 5 182 332 en ambos para `system01`, `sysaux01` y `academia01`. Tras el `CHECKPOINT`, los dos pasaron a **5 188 497**.

Si coinciden y el cierre fue limpio, abre sin recuperar. Si la cabecera va por detrás del control file, ese archivo necesita recuperación de medios. Si el cierre no fue limpio, SMON hace la recuperación de instancia desde el último checkpoint. PDB$SEED (con_id 2) se queda en 2 095 151 porque es de solo lectura.

**14. ¿Qué protege la multiplexación del control file en el mismo volumen?** (`09-multiplexar-controlfile.script.log`: control01, 02 y 03, de 18 792 448 bytes cada uno)
- **Protege** de la pérdida o corrupción de un archivo: un `rm` accidental, un bloque dañado o una escritura fallida en una copia. Lo demostré en el simulacro B.
- **No protege** de perder el disco o el volumen: las tres copias están en `/opt/oracle/oradata/FREE/` del mismo volumen Docker.

En producción, cada copia iría en un disco, controlador o grupo ASM distinto (por ejemplo +DATA y +FRA). Además se guardaría el control file con RMAN (`CONFIGURE CONTROLFILE AUTOBACKUP ON`) y en texto (`BACKUP CONTROLFILE TO TRACE`, que hice en `controlfile_lab5.trc`: un `CREATE CONTROLFILE … ARCHIVELOG` con 3 grupos de 200 MB y todos los datafiles, `09-create-controlfile.script.log`).

**15. CURRENT, ACTIVE e INACTIVE, y los tres borrados rechazados** (`10-redo.script.log`):
- **CURRENT** (grupo 1 con la secuencia 13, después grupo 2 con la 14): LGWR está escribiendo en él.
- **ACTIVE** (grupo 3 con la 12 tras el cambio, y el 1 con la 13 tras el segundo): ya no se escribe, pero contiene redo de bloques que DBWn aún no ha llevado a los datafiles. Haría falta para una recuperación de instancia.
- **INACTIVE** (grupo 2 con la 11 al principio): el checkpoint ya lo cubre y está archivado, así que se puede reutilizar.

Oracle rechazó:
- **4a.** Borrar el grupo CURRENT (**ORA-01623**): LGWR lo está usando.
- **4b.** Borrar un miembro del grupo CURRENT (**ORA-01609**): no se tocan los miembros del grupo en uso.
- **4c.** Borrar otro grupo dejando uno solo (**ORA-00350**, necesita archivarse): en ARCHIVELOG no se puede eliminar redo sin archivar, y además hacen falta al menos dos grupos para poder cambiar de log.

**16. La cadena de la FRA llena** (`11-fra-llena.script.log`):
1. La FRA pasa a 2 MB (`SCOPE = MEMORY`), por debajo de lo que ocupa un solo archivado.
2. `ARCHIVE LOG CURRENT` pide archivar el grupo 1 (secuencia 16). ARCn no puede escribir: **ORA-19809** (límite superado), **ORA-16038** (el log no se puede archivar) y **ORA-00312** con los dos miembros.
3. En el alert log aparece **ORA-19815**: `db_recovery_file_dest_size of 2097152 bytes is 100.00% used`.
4. Los grupos 1 y 2 quedan `ARC = NO`. LGWR puede seguir mientras quede un grupo archivado al que pasar. Cuando todos los grupos están sin archivar, ningún grupo se puede reutilizar: las sesiones esperan en **`log file switch (archiving needed)`** y las conexiones nuevas reciben **ORA-00257**. La base deja de aceptar cambios.
5. Solución: la FRA vuelve a 4 GB y **ARCn reintenta solo**. Los grupos 1 y 2 pasan a `ARC = YES` y la FRA queda en 4 096 MB con 8,3 MB usados.

El SPFILE nunca tuvo el valor de 2 MB (solo `MEMORY`), así que un reinicio tampoco lo habría dejado roto.

### 8.1.5 Undo, WAL y simulacros (M a P)

**17. "Lectores no bloquean a escritores"** (`12-lectura-consistente.script.log`):
1. B lee la fila 101 mientras A la tiene modificada sin confirmar (EGRESADO) y ve **ACTIVO**, el valor confirmado, reconstruido con el undo. No espera.
2. La transacción de A ya ocupa **1 bloque y 1 registro de undo** (segmento 10, SID 228).
3. A tiene un bloqueo **TM modo 3** (row exclusive) sobre ACA_ESTUDIANTES y un **TX modo 6** sobre su transacción.
4. Solo cuando B intenta **bloquear** la fila (`FOR UPDATE WAIT 3`) choca con el TX: **ORA-00054**.

Leer no pide bloqueos, así que ni el lector espera al escritor ni el escritor al lector. Solo chocan dos escritores. Después A confirma, B ve EGRESADO, la consulta flashback de hace 40 s devuelve ACTIVO y la fila se repara con el undo.

**18. ¿Por qué un DELETE genera más undo que un INSERT? ¿Por qué el ROLLBACK genera redo?** (`12-undo-y-redo.script.log`, 10 000 pedidos)

| | Undo | Redo total | …del cual describe el undo | Redo del ROLLBACK |
|---|---|---|---|---|
| INSERT | 143 bloques (1 144 KB) | 4 478 KB | 1 870 KB | 343 KB |
| UPDATE | 71 bloques (568 KB) | 1 258 KB | 540 KB | 751 KB |
| DELETE | **427 bloques (3 416 KB)** | **6 627 KB** | 3 262 KB | **4 700 KB** |

- **DELETE:** para deshacerlo hay que guardar la **fila entera** y sus entradas de índice.
- **INSERT:** basta con "borra este ROWID".
- **ROLLBACK:** deshacer es aplicar cambios a bloques (reinsertar 10 000 filas), y todo cambio de bloque genera redo para poder rehacerlo si la instancia cae a mitad.
- **El undo también genera redo** (columna "describe el undo"): los bloques de undo son bloques como los demás y también deben sobrevivir a una caída.

**19. ¿Dónde está la garantía de durabilidad?** (`13-lgwr-dbwn.script.log`)
- **Justo después del COMMIT, en el redo log online.** El paso 1 generó **1 779 KB de redo con 2 escrituras de LGWR**, **0 bloques escritos por DBWn** y **231 bloques de la tabla sucios** solo en memoria. Si la instancia cayera, el redo permite rehacerlos.
- **Después del checkpoint, en los datafiles.** El paso 2: **351 bloques escritos por DBWn** y **0 sucios**. Ese redo ya no hace falta para la recuperación de instancia (sí para la de medios, por eso se archiva).

**20. Simulacro A: roll forward y roll back** (`14a-caida-instancia.script.log`).
Antes del `SHUTDOWN ABORT`, la fila 102 pasó a EGRESADO **con COMMIT** y la 103 a INACTIVO **sin COMMIT**. Ninguno de los dos bloques tenía por qué estar en el datafile: el ABORT no hace checkpoint. Al hacer `STARTUP`, el alert log cuenta:
- `Beginning crash recovery of 1 threads` y `Recovery starting at checkpoint rba (logseq 20 block 4056), scn 5191698`: empieza en el último checkpoint;
- `read 10 KB redo, 6 data blocks need recovery` y `Completed crash recovery`;
- `Thread 1 opened at log sequence 21`.

El **roll forward** aplica el redo online a esos 6 bloques: rehace el cambio confirmado de la 102, pero también el de la 103 y el undo que lo protege, porque el redo no distingue entre confirmado y no confirmado. Con la base abierta, el **roll back** usa ese undo para deshacer la transacción sin COMMIT. Resultado: **102 = EGRESADO** (no se perdió nada confirmado) y **103 = ACTIVO** (lo no confirmado desapareció). Nadie tuvo que intervenir.

**21. Simulacros C y D: RTO y RPO.**
- **C (DROP … PURGE + restauración completa): RTO = 295 s.** El RPO real fue "todo lo hecho en los 4 s entre la copia y el fallo". Aquí fue casi nada porque la copia se hizo justo antes, pero con la copia de anoche serían horas de trabajo perdido en **toda** la base, no solo en la tabla.
- **D (pérdida de `academia01.dbf` + RMAN): RTO = 30 s** (31 s desde el fallo). **RPO = 0**: la fila 104, cambiada después de la copia RMAN, volvió como EGRESADO porque `RECOVER` aplicó el redo archivado y el online.

Son tan distintos porque **C devuelve toda la base a un instante pasado**: para el contenedor, descomprime 1,3 GB y sustituye el volumen. **D restaura solo un archivo** (la pieza RMAN de 38 MB) **y lo avanza con el redo** hasta el presente. Eso solo es posible en ARCHIVELOG con una copia RMAN. En C, con ARCHIVELOG y RMAN, lo profesional habría sido `RECOVER TABLE … UNTIL` (O4) para no perder lo hecho en otras tablas.

**22. Errores ORA- del bloque 5 de mi runbook** (`15-healthcheck.spool.log`):

| Error | Clasificación | Qué lo explica |
|---|---|---|
| ORA-00202 control03.ctl y "ORA-205 signalled during ALTER DATABASE MOUNT" (16:14) | Efecto del laboratorio | Simulacro B: borré control03.ctl a propósito |
| ORA-01110 academia01.dbf y ORA-63999 data file suffered media failure (16:25) | Efecto del laboratorio | Simulacro D: borré el datafile 16. Con ORA-63999, Oracle cerró FREEPDB1 para protegerla (por eso el script recibió ORA-01089 y reparó con la PDB montada) |
| ORA-01113 file 21 needs media recovery (16:26, dos veces) | Efecto del laboratorio | También del simulacro D: el cierre forzado de FREEPDB1 dejó sus demás datafiles sin checkpoint de cierre. El 21 es, por número, el creado por V004 (`tiendasur01.dbf`, el siguiente a `fintech01` = 20). Al abrir la PDB, Oracle la recuperó solo: la PDB quedó READ WRITE y la verificación lee los 100 000 / 1 000 000 de TiendaSur |
| ORA-00800 Set Priority Failed [LGWR] / [VKTM] (16:20 y 16:24) | Ruido conocido del entorno | El contenedor no tiene permiso para subir la prioridad de LGWR y VKTM. Ya lo clasifiqué en el Lab 4; sale en cada arranque (aquí, tras la restauración del simulacro C y la reapertura del D) |

Ninguno es un incidente real. En producción, ORA-63999 y ORA-01110 sí lo serían: son exactamente el síntoma del runbook `docs/runbooks/perdida-datafile.md`.

---

## Preguntas tipo examen de cada Parte

| P | Resp. | Justificación (y dónde lo vi) |
|---|---|---|
| B1 | **B** | E-Rows ≫ A-Rows en una columna sesgada = falta histograma. Con FREQUENCY el optimizador sabe que 'P' es el 2 % (`01-perfil`). |
| C1 | **C** | BLEVEL 2 = altura 3: 3 lecturas de índice + 1 de tabla = 4 (PK_PEDIDO: Buffers 3 + 1, `02-anatomia`). |
| C2 | **C** | 500² = 250 000 < 2 000 000 ≤ 500³: hacen falta 3 niveles de rama + hojas, es decir, 1 + ⌈log₅₀₀ 2·10⁶⌉ = 4. |
| D1 | **B** | Pocos valores, carga nocturna y combinaciones libres: bitmaps con BITMAP AND (Q14: 4 073 → 528). |
| D2 | **A, C** | Q7 cubriente no toca la tabla (3 lecturas), pero ocupa 40 MB y suma bloques a cada escritura. Oracle no tiene INCLUDE. |
| E1 | **B** | CF ≈ r: el 3 % es muy superior a 1/bfr = 1/125 = 0,8 %. Con mi curva, el índice malo ya pierde al 1 %. |
| F1 | **B** | VARCHAR2 comparado con un número → TO_NUMBER sobre la columna (Q3: `filter(TO_NUMBER("CODIGO_POSTAL")=30001)`). |
| F2 | **A, C** | Rango semiabierto del día o BETWEEN hasta el último segundo. B pierde las horas; D y E siguen aplicando algo a la columna. |
| G1 | **B** | INVISIBLE: el optimizador lo ignora, Oracle lo sigue manteniendo y se revierte al instante (IX_PED_IMPORTE en la Parte G). |
| G2 | **B** | ≈ 2 bloques por índice e INSERT (10,2 con 4 índices frente a 20,2 con 9) × 500/s ≈ 1 000. |
| H1 | **B** | COALESCE: 226 → 2 lecturas, en línea y barato (`07c-remedios`). |
| H2 | **A, C** | Reparte la hoja caliente, pero un rango ya no puede usarlo: 4 → 866 lecturas, TABLE ACCESS FULL (`07a-crecimiento`). |
| I1 | **B** | SCN de checkpoint del control file frente a la cabecera (`08-scn-checkpoint`). |
| J1 | **B** | Oracle escribe en todas las copias. Si una falla, la instancia se detiene: hay que sustituirla o quitarla de CONTROL_FILES. |
| J2 | **A, C** | Nombres y rutas de archivos y SCN de checkpoint (`v$controlfile_record_section`: DATAFILE, FILENAME, LOG HISTORY…). |
| K1 | **C** | ACTIVE: sus cambios aún no están en los datafiles (grupo 3, secuencia 12, en `10-redo`). |
| L1 | **B** | Primero el tamaño: ORA-02097/ORA-19802 en `11-activar-archivelog`. |
| L2 | **A, C** | Más espacio en la FRA (lo que resolvió mi escenario) o copia de los archivados con RMAN y DELETE INPUT. Nunca `rm`. |
| M1 | **C** | B vio ACTIVO mientras A tenía EGRESADO sin confirmar. |
| M2 | **C** | DELETE: 427 bloques de undo frente a 143 del INSERT y 71 del UPDATE. |
| M3 | **B, D** | Más retención y tamaño de undo; GUARANTEE si la consulta es crítica. |
| N1 | **A** | Tras el COMMIT: redo escrito por LGWR y 0 bloques de DBWn (`13-lgwr-dbwn`). |
| N2 | **B, C** | En un checkpoint (351 bloques en el paso 2) y cuando falta buffer libre. |
| O1 | **B** | Simulacro A: STARTUP y "Completed crash recovery" sin intervención. |
| O2 | **B, D** | Simulacro B: copiar una copia sana (lo que hice), o quitar la perdida de CONTROL_FILES. |
| O3 | **B** | Simulacro D: OFFLINE, RESTORE, RECOVER, ONLINE con la base abierta. |
| O4 | **D** | RMAN RECOVER TABLE (PITR de una tabla). FLASHBACK TO BEFORE DROP no sirve tras PURGE, y restaurar la base perdería el resto. |

## Simulacro de examen 1Z0-182

| S | Resp. | Parte | Justificación |
|---|---|---|---|
| S1 | **B** | E | CF ≈ filas: cada fila del rango está en un bloque distinto (IX_PED_CLIENTE: 999 041). |
| S2 | **A, C** | D, F | Índice funcional (Q1 1 486 → 4) o, como el e-mail se guarda en minúsculas, `email = LOWER(:e)` (1 486 → 4 sin índice nuevo). |
| S3 | **B** | F | TO_NUMBER sobre la columna (plan de Q3). |
| S4 | **B** | D | Bitmap en baja cardinalidad, solo lectura de día (Q14). |
| S5 | **B** | D | Q6 solo ciudad: INDEX SKIP SCAN IX_CLI_PAIS_CIUDAD (144 lecturas). |
| S6 | **B** | G | INVISIBLE y observar (IX_PED_IMPORTE). |
| S7 | **A, C** | H | COALESCE y SHRINK SPACE son en línea (226 → 2 lecturas). |
| S8 | **B** | H | REVERSE reparte las inserciones y rompe los rangos (866 lecturas). |
| S9 | **C** | G | UPDATE de columna no indexada: 2 bloques por fila con 4 o con 9 índices. |
| S10 | **B** | C | Fan-out, que depende del tamaño de la clave (UX_CLI_EMAIL altura 3 frente a PK_CLIENTE altura 2 con las mismas filas). |
| S11 | **A, C** | D | IOT: la fila está en el índice; Q15 IOT 3 lecturas frente a 4 del montículo. |
| S12 | **B** | I | Checkpoint SCN del control file frente a la cabecera. |
| S13 | **C** | I | CKPT actualiza control file y cabeceras (DBWn escribe los bloques). |
| S14 | **B, E** | Lab 4 | En NOMOUNT hay instancia y parámetros, pero no control file: `v$database` y `v$logfile` fallan con ORA-01507. |
| S15 | **B** | L | SHUTDOWN IMMEDIATE, STARTUP MOUNT, ARCHIVELOG, OPEN (es el camino de `11-activar-archivelog.sh`). |
| S16 | **B** | K | INACTIVE y archivado: CLEAR LOGFILE GROUP lo recrea sin pérdida. |
| S17 | **A, C** | M | Lectura consistente y flashback query (pasos 1 y 6). |
| S18 | **B** | M | El undo son bloques que también deben rehacerse tras una caída (1 870 de 4 478 KB del INSERT describen el undo). |
| S19 | **A** | N | COMMIT = redo en el log online (LGWR), no datafiles. |
| S20 | **A** | I | Menor MTTR objetivo: checkpoints incrementales más agresivos y menos redo que aplicar al arrancar. |
| S21 | **B** | L | ARCn no puede archivar (FRA llena: ORA-19809/16038). |
| S22 | **B** | O | Primero aislar el archivo (OFFLINE) para que el resto siga en servicio (simulacro D). |
| S23 | **B** | O | SYSTEM no puede ir OFFLINE con la base abierta: ABORT, MOUNT, RESTORE, RECOVER, OPEN. |
| S24 | **B** | O | Sin redo archivado solo queda la última copia en frío; se pierde lo posterior (como el simulacro C). |
| S25 | **B, D** | M | UNDO_RETENTION y tamaño de undo; RETENTION GUARANTEE si es crítica. |
| S26 | **A** | L | `v$recovery_area_usage` (ARCHIVED LOG en `11-activar-archivelog`). |
