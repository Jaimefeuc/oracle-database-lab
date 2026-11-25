# Lab 3 — Respuestas de comprobación

## Docker

**1. ¿Qué diferencia hay entre una imagen y un contenedor?**
La imagen es una plantilla de solo lectura (por ejemplo `hello-world` o `alpine:3.20`) y el contenedor es una instancia que se ejecuta a partir de ella. En G2, `docker run hello-world` creó un contenedor desde la imagen, imprimió su mensaje y terminó; la imagen siguió en `docker images`. En G4 creé el contenedor `prueba` desde `alpine:3.20`: tenía su propio hostname y su propio sistema de archivos, pero la imagen no cambió. Con una misma imagen puedo crear tantos contenedores como quiera.

**2. En G5 `nota.txt` desapareció y en G6 no. ¿Por qué?**
En G5 el archivo estaba escrito en la capa del propio contenedor (`/tmp`). Al hacer `docker rm prueba` esa capa se borró, y `prueba2` arrancó limpio desde la imagen. En G6 el archivo se guardó en `/datos`, que era el volumen `datos-prueba` montado con `-v`. El volumen vive fuera del ciclo de vida del contenedor, así que el segundo contenedor (otro distinto, con `--rm`) encontró el dato.

**3. `docker ps` frente a `docker ps -a`, y `Exited (0)`.**
`docker ps` solo lista los contenedores en marcha y `docker ps -a` lista todos, también los detenidos. `Exited (0)` quiere decir que el contenedor ya no corre y que su proceso principal terminó bien (código 0). Un código distinto de 0 indica que terminó con error.

**4. En `-p 8181:8181`, ¿qué número es de mi equipo? ¿Qué pasaría con `-p 80:8080` en nginx?**
El formato es `anfitrión:contenedor`: el primer número es el puerto de mi equipo y el segundo, el del contenedor. Con `-p 80:8080`, lo que llegara al puerto 80 de mi equipo se enviaría al 8080 del contenedor, pero nginx escucha en el 80, así que la página no cargaría. Lo correcto era `-p 8080:80`.

**5. ¿Por qué el contenedor de Oracle sigue en marcha y el de hello-world termina solo?**
Un contenedor vive lo que vive su proceso principal. El de `hello-world` imprime un texto y termina, así que el contenedor pasa a `Exited`. En Oracle el proceso principal es el motor de la base de datos, que está pensado para seguir ejecutándose, así que el contenedor se queda `Up`.

**6. ¿Qué es el digest y por qué lo registramos si usamos `:latest`?**
El digest (`sha256:...`) es la huella exacta del contenido de la imagen: dos imágenes con el mismo digest son idénticas bit a bit. `:latest` es una etiqueta móvil que mañana puede apuntar a otra versión. Dejar el digest en la evidencia 04 permite saber exactamente qué versión de Oracle instalé aunque `:latest` cambie (*pin the version*).

**7. ¿Qué comando borraría de verdad los datos de Oracle? ¿Por qué `docker rm oralab-26ai` no lo hace?**
`docker volume rm oralab-26ai-data`, o un `docker system prune -a --volumes` lanzado con el contenedor parado. `docker rm oralab-26ai` solo borra el contenedor: los datafiles están en el volumen con nombre montado en `/opt/oracle/oradata`, que sobrevive y se puede volver a montar en un contenedor nuevo.

## Git, organización y evidencia

**8. ¿Por qué todo se hace dentro de `oracle-database-lab` con Issue, branch y PR?**
Porque preparar el entorno es un cambio de infraestructura como cualquier otro. Así queda reproducible (con los scripts se puede reconstruir), es verificable (el reviewer ve los scripts y la salida real) y sirve de onboarding para cualquiera que llegue. Además se conserva el historial y la protección de `main` del Lab 2. En una carpeta suelta sería un *snowflake server* que nadie sabría reconstruir.

**9. `source 00-config.sh` frente a `bash 00-config.sh`.**
`bash` ejecuta el script en una shell hija: las variables se crean ahí y se pierden al terminar. `source` lo ejecuta en mi shell actual, así que `CONT_NAME`, `EVID`, la función `ts` y el resto quedan disponibles para los comandos siguientes. Por eso las constantes se cargan con `source`, y en cada terminal nueva hay que repetirlo.

**10. Explica `20260915T091230Z_02-docker.script.log`.**
- `20260915T091230Z`: fecha y hora en formato ISO 8601 compacto, en UTC (la `Z`); son las 09:12:30 UTC del 15/09/2026. Ordena la evidencia cronológicamente y no depende de la zona horaria.
- `02`: número del paso que la produjo (Parte F, script `02-verificar-docker.sh`).
- `docker`: descripción en kebab-case.
- `.script.log`: salida de terminal; si fuera de una sesión SQL sería `.spool.log`.

**11. ¿Para qué sirve `.gitattributes` y qué error evita?**
Obliga a que `.sh`, `.sql` y `.md` se guarden siempre con finales de línea LF, use cada persona el sistema que use. Evita que un script editado en Windows llegue con CRLF y falle en Linux o en el contenedor con `$'\r': command not found`. También evita los diffs llenos de cambios invisibles.

**12. ¿Por qué *Create a merge commit* y no *Squash and merge*?**
Porque en este PR cada commit corresponde a una Parte y tiene valor propio: se ve cuándo y cómo se verificó cada cosa, con su evidencia. El squash lo juntaría todo en un único commit y perderíamos ese historial paso a paso.

## Seguridad

**13. Las cuatro capas de la estrategia de contraseñas, y qué pasa si te saltas la primera.**
1. Añadir `config/.env` (y `backups/`) a `.gitignore` antes de crear el archivo.
2. Versionar una plantilla sin secretos, `config/.env.example`.
3. Tener el archivo real `config/.env` solo en local, comprobando con `git check-ignore -v` que Git lo ignora.
4. Cargar las claves con `set -a; source config/.env; set +a` y usar `"$ORACLE_PWD"`, sin teclearlas nunca.

Si me salto la primera, `config/.env` aparece en `git status` y un `git add .` lo subiría con la contraseña real al historial, de donde ya no se puede quitar solo con borrarlo.

**14. ¿Por qué no escribir la contraseña directamente en `docker run`, aunque el script no se suba?**
Porque todo lo que tecleo queda en `~/.bash_history` en texto plano. Con `"$ORACLE_PWD"` solo queda el nombre de la variable. Además, una contraseña escrita en un comando acaba fácilmente en capturas, en grabaciones de `script` o en un copiar y pegar.

**15. Si descubro la contraseña en un commit ya publicado, ¿basta con borrarla en un commit nuevo?**
No: sigue en el historial y cualquiera puede verla navegando hacia atrás. Hay que darla por comprometida y rotarla, es decir, cambiar la contraseña y recrear el contenedor con la nueva en `config/.env`, y avisar al docente para limpiar la branch. Y no hacer más push hasta que esté resuelto.

## Oracle y herramientas

**16. ¿Por qué no usamos SPOOL ni `@archivo.sql` con el sqlplus del contenedor, y qué hicimos?**
Porque sqlplus se ejecuta dentro del contenedor. Un SPOOL escribiría el archivo en el sistema de archivos del contenedor, no en mi repositorio, y `@archivo.sql` buscaría el archivo dentro del contenedor, donde no existe (SP2-0310). Lo que hicimos fue usar `docker exec -i ... sqlplus -s ... < archivo.sql`, que envía el archivo de mi equipo por la entrada estándar, y `| tee` para guardar la salida en el repo. Con SQLcl, que está instalado en mi equipo, sí usamos SPOOL (evidencia 10).

**17. ¿Qué hace `WHENEVER SQLERROR EXIT SQL.SQLCODE` en V000 y V001?**
Si cualquier sentencia falla, sqlplus se detiene y sale con el código de error. Así `08-aplicar-migraciones.sh` lo detecta y V001 no se ejecuta sobre un V000 a medias. Sin esa línea, sqlplus seguiría ejecutando las sentencias siguientes sobre un estado inconsistente (por ejemplo, crear tablas en un esquema que no se llegó a crear) y el script parecería terminar bien.

**18. ¿Qué es una migración y por qué no se editan V000 y V001 una vez aplicadas?**
Es un script SQL versionado y numerado que lleva la base de datos de un estado al siguiente, aplicado en orden (V000, V001…), como hacen Flyway o Liquibase. Una vez aplicada no se edita, porque las bases donde ya se ejecutó no volverían a correrla y cada entorno acabaría distinto. Si hay que corregir algo, se crea una migración nueva (V002…).

**19. ¿Por qué en SQL Developer se usa el servicio FREEPDB1 y no FREE ni un SID?**
FREEPDB1 es la PDB, la base de datos de trabajo donde están los 5 esquemas de negocio. FREE es el contenedor raíz (CDB$ROOT), donde no se debe trabajar. Además, en la arquitectura multitenant las PDB se alcanzan por *service name*, no por SID; con SID o con FREE acabaría en el root o recibiría ORA-12505.

**20. ¿Qué aporta SQLcl frente a SQL*Plus y por qué dominar ambas?**
SQLcl es la herramienta moderna: autocompletado, historial, formato automático (`SET SQLFORMAT ansiconsole`), conexiones guardadas (`CONNECT -save`, `CONNMGR`), integración con Liquibase, y se instala en mi equipo, así que el SPOOL va directo al repo. SQL*Plus existe en cualquier servidor Oracle desde siempre: cuando a las 3 de la mañana solo hay una terminal en el servidor, es lo que hay. Por eso un DBA tiene que manejar las dos.

## Entorno de trabajo

**21. ¿Por qué pasamos de Git Bash a Ubuntu en WSL 2?**
Porque Oracle, Docker y los servidores reales son Linux, y en WSL 2 trabajo con un Ubuntu de verdad (mismos comandos, rutas y `apt`). Problemas concretos de Git Bash que desaparecen:
- Convierte rutas como `/opt/...` en rutas de Windows y rompe argumentos de Docker.
- `docker run -it` falla con "not a TTY" y hace falta `winpty`.
- No trae `free`, `ss`, `htop` ni la mayoría de utilidades de administración.
- Las herramientas Java dan problemas al pedir contraseñas.

**22. ¿Por qué clonar en `~/oracle-database-lab` y no en `/mnt/c/...`? ¿Y por qué bash frente a zsh?**
Trabajar sobre `/mnt/c` cruza dos sistemas de archivos: Git y Docker van varias veces más lentos, se pierden permisos de Linux como el de ejecución y vuelven los problemas de finales de línea. En `/home` todo es Linux nativo. Bash es la shell por defecto de prácticamente todos los servidores (Ubuntu, RHEL, Oracle Linux), así que un script en bash funciona en cualquier sitio. zsh es cómodo para el uso interactivo, pero tiene diferencias sutiles (arrays, globbing) y no suele estar instalado en un servidor.
