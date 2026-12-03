# Preguntas posibles en la defensa

Banco de preguntas que el ingeniero puede hacer, con respuestas listas para decir en voz alta. Están agrupadas por tema y usan el vocabulario visto en clase (Tema 2).

> **Consejo:** no memorices palabra por palabra. Entiende la idea y responde con tus palabras. Si puedes, **demuestra en vivo** (la guía de pruebas indica el comando). Mostrar convence más que explicar.

**Leyenda:** ⭐ pregunta muy probable · 🔥 pregunta difícil o "trampa"

---

## 1. Conceptos generales

### ⭐ ¿Qué es una Base de Datos Distribuida?
> Es una colección de bases de datos **lógicamente relacionadas** pero **físicamente separadas** en varios nodos conectados por una red. El SGBDD hace que el usuario la vea como una sola base de datos. En nuestro proyecto son 6 servidores PostgreSQL, uno por región, y desde La Paz se consultan como si fueran una sola base.

### ⭐ ¿Qué diferencia hay entre una BDD y una base de datos en una carpeta compartida?
> Los nodos de una BDD **no comparten memoria ni discos**: cada uno tiene su propio procesamiento y almacenamiento, y se comunican **por paso de mensajes** a través de la red. En nuestro caso, cada contenedor tiene su RAM, su volumen de disco y su IP propios.

### ¿Su BDD es homogénea o heterogénea?
> **Homogénea**: los 6 nodos usan el mismo SGBD (PostgreSQL 16) y el mismo esquema local. Una heterogénea mezclaría motores distintos, por ejemplo PostgreSQL con SQL Server.

### ⭐ ¿Qué es la autonomía local y cómo la demuestran?
> Es la capacidad de cada nodo de gestionar sus datos y ejecutar sus transacciones **sin depender de un nodo central**. La demostramos cortando la red de Beni: Beni sigue vendiendo con sus clientes, su inventario y su copia del catálogo (prueba 7).

### ¿La distribución garantiza la tolerancia a fallos?
> **No.** Distribuir no basta; hacen falta mecanismos. Nosotros tenemos: consultas tolerantes a fallos (`ventas_nacionales_disponibles`), *replication slots* que guardan los cambios para los nodos caídos, 2PC con bitácora y un procedimiento de recuperación.

---

## 2. Diseño y fragmentación

### ⭐ ¿Qué tipos de fragmentación usaron y dónde?
> - **Horizontal (σ)** en VENTAS: cada nodo guarda las ventas de sus departamentos.
> - **Derivada** en DETALLE_VENTA (sigue a su venta) e INVENTARIO (sigue a su almacén).
> - **Vertical (π)** en CLIENTES: datos públicos (FC1) en cada nodo, datos financieros (FC2) solo en La Paz.
> - **Mixta**: FC1 además está fragmentado horizontalmente por departamento.

### ⭐ ¿Cómo comprueban que la fragmentación es correcta?
> Con las tres reglas vistas en clase:
> - **Completitud:** los 9 departamentos están cubiertos por algún fragmento.
> - **Disyunción:** ningún departamento está en dos fragmentos, y el `CHECK` impide guardar una venta en el nodo equivocado.
> - **Reconstrucción:** VENTAS = FV1 ∪ … ∪ FV6 con la vista `ventas_nacionales` (UNION ALL), y CLIENTES = FC1 ⋈ FC2 con `clientes_completos` (JOIN por `id_cliente`).

### ¿Por qué la fragmentación vertical repite `id_cliente` en los dos fragmentos?
> Porque la clave primaria debe estar en todos los fragmentos verticales para poder **reconstruir** con un JOIN. Es la excepción a la disyunción que se vio en clase.

### ⭐ ¿Por qué fragmentar por departamento y no por fecha o por producto?
> Porque el **95 % de las operaciones son locales**: una venta en Santa Cruz la registra Santa Cruz. Tener los datos donde se generan elimina la latencia de red y da autonomía local. Por fecha, todas las ventas del día irían al mismo nodo y no habría autonomía regional.

### ¿Por qué Tarija tiene también Chuquisaca (y Oruro Potosí, Beni Pando)?
> Lo define el enunciado: son **sub-nodos regionales**. Agrupar departamentos de menor volumen reduce costos de infraestructura sin perder cercanía geográfica.

### 🔥 ¿Por qué DETALLE_VENTA no tiene `departamento_id` si dicen que está fragmentada?
> Porque usamos **fragmentación derivada**: DETALLE_VENTA_i = DETALLE_VENTA ⋉ VENTAS_i. Cada detalle vive en el nodo de su venta, y lo garantiza la **clave foránea local** a `ventas`. No hace falta repetir el departamento.

### ¿Cómo evitan que dos nodos generen el mismo ID?
> Cada nodo genera sus IDs en un **rango propio**: nodo × 10.000.000. Las ventas de Santa Cruz empiezan en 20.000.001 y las de Beni en 60.000.001. Así no hace falta coordinarse por la red para generar un ID.

### 🔥 ¿Y si un cliente de La Paz compra en Santa Cruz?
> La venta pertenece al lugar donde se hace (Santa Cruz), así que el cliente se registra en el nodo de Santa Cruz y la venta queda local. **Limitación:** la misma persona podría quedar registrada en dos nodos con IDs distintos. La mejora sería un registro global de clientes por NIT, consultado en La Paz al crear el cliente.

---

## 3. Replicación

### ⭐ ¿Qué tablas replicaron y por qué?
> PRODUCTOS_CATALOGO, con **replicación total** en los 6 nodos. Se **lee en cada venta** y **cambia poco**, así que tenerla local hace las ventas 100 % locales, sin red. Las ventas no se replican porque se escriben mucho: replicarlas sería muy caro.

### ⭐ ¿La replicación es síncrona o asíncrona? ¿Por qué?
> **Asíncrona.** La Paz confirma el cambio de precio de inmediato y lo propaga después. La consistencia es **eventual**: lo demostramos en la prueba 8, donde Beni aislado recibió el precio al volver.
> No usamos síncrona porque, si Beni (con poco ancho de banda) se cae, La Paz no podría modificar ningún precio. Un precio desactualizado unos segundos es aceptable; bloquear las ventas no lo es.

### ¿Qué esquema de actualización de réplicas usan?
> **Copia Primaria (Primary-Copy):** solo La Paz puede modificar el catálogo. En los nodos 2 a 6, un **trigger** impide modificar la réplica localmente, lo que evita conflictos de escritura.

### 🔥 ¿Cómo sabe La Paz qué cambios le faltan a Beni?
> Cada suscriptor tiene un **replication slot** en La Paz, que guarda la posición (LSN) hasta donde ese nodo recibió cambios. La Paz conserva en su registro de cambios (WAL) todo lo posterior. Se ve en `estado_replicacion` (columna `bytes_pendientes`).

### 🔥 ¿Y si Beni estuviera caído muchos días?
> La Paz acumularía WAL para Beni y podría llenarse el disco. En producción se limita con el parámetro `max_slot_wal_keep_size`. Si se supera, Beni se vuelve a sincronizar desde cero.

---

## 4. Transparencia y consultas distribuidas

### ⭐ ¿Cómo logran la transparencia de localización?
> Con **postgres_fdw**: La Paz ve las tablas de los otros nodos como **tablas foráneas**. Encima creamos **vistas distribuidas** como `ventas_nacionales`, que unen los 6 fragmentos. El analista escribe `SELECT * FROM ventas_nacionales` sin saber que son 6 servidores.

### ⭐ ¿Qué es postgres_fdw? ¿Tiene equivalente en SQL Server?
> Un *Foreign Data Wrapper*: una extensión que permite consultar tablas de otro servidor PostgreSQL como si fueran locales. Su equivalente en SQL Server son los **Linked Servers** (`sp_addlinkedserver`) y las consultas de 4 partes `servidor.bd.esquema.tabla`.

### ⭐ ¿Cómo optimizan las consultas distribuidas? (diapositivas 29 a 32)
> El costo dominante es la red: **Costo Total = I/O + CPU + Red**. El sistema aplica:
> 1. **Eliminación de fragmentos irrelevantes:** con `WHERE departamento_id='SC'` solo consulta Santa Cruz, gracias a los `CHECK` en las tablas foráneas.
> 2. **Push-down de selección y proyección:** el `WHERE` y las columnas pedidas se ejecutan **en el nodo remoto**, y solo viaja el resultado.
>
> Se ve con `EXPLAIN VERBOSE` en la línea `Remote SQL` (prueba 5B).

### ¿Cómo hacen un JOIN entre nodos?
> postgres_fdw trae las filas necesarias del nodo remoto y el JOIN se hace en La Paz. Ejemplo: la vista `ventas_tarija_con_credito` une ventas de Tarija con el fragmento financiero de La Paz (prueba 6).

### 🔥 ¿Qué pasa con `SELECT * FROM ventas_nacionales` si Beni está caído?
> **Falla**, porque necesita los 6 fragmentos y uno no responde. Es correcto: no queremos un informe nacional incompleto sin aviso. Para reportes con nodos caídos está `ventas_nacionales_disponibles()`, que devuelve lo disponible y **avisa** qué nodo falta. Además, las consultas que no necesitan a Beni (por ejemplo `WHERE departamento_id='SC'`) siguen funcionando.

---

## 5. Transacciones distribuidas y 2PC

### ⭐ ¿Qué es el 2PC y por qué lo necesitan?
> El **Compromiso en Dos Fases** garantiza que una transacción que modifica varios nodos se haga **completa en todos o en ninguno** (atomicidad). En el traspaso Santa Cruz → Beni, si solo se hiciera una parte, se perdería o duplicaría mercadería.
> - **Fase 1 (votación):** cada nodo ejecuta `PREPARE TRANSACTION`, guarda los cambios en disco y vota SÍ.
> - **Fase 2 (decisión):** si todos votaron SÍ, `COMMIT PREPARED` en todos; si alguno falla, `ROLLBACK PREPARED`.

### ⭐ ¿Qué pasa si Beni se cae a mitad del traspaso?
> **Demostrar con la prueba 10.** Santa Cruz alcanza a prepararse (vota SÍ), pero Beni no responde. Como no todos votaron SÍ, el coordinador decide abortar y ejecuta **ROLLBACK PREPARED en Santa Cruz automáticamente**. El stock queda igual en los dos nodos.

### ⭐ ¿Dónde está el código del 2PC?
> En `coordinador/coordinador_2pc.py`. Usa los comandos nativos de PostgreSQL `PREPARE TRANSACTION`, `COMMIT PREPARED` y `ROLLBACK PREPARED`. Cada nodo tiene `max_prepared_transactions=50` en `docker-compose.yml`.

### 🔥 ¿Qué pasa si Beni se cae DESPUÉS de votar SÍ?
> Es el caso crítico. Un nodo que votó SÍ **ya no puede decidir solo**: prometió confirmar si se lo piden. Su transacción queda **preparada en disco** (`pg_prepared_xacts`), incluso si se reinicia. Cuando vuelve, `recuperar` consulta la decisión en la **bitácora del coordinador** (en La Paz) y ejecuta COMMIT PREPARED (prueba 11).

### 🔥 ¿Qué pasa si se cae el COORDINADOR?
> - **Antes de registrar la decisión:** las transacciones preparadas quedan en duda. `recuperar` ve que la bitácora no dice COMMIT y aplica ROLLBACK (**presunción de aborto**).
> - **Después de registrar la decisión:** `recuperar` aplica COMMIT.
>
> Es la debilidad conocida del 2PC: es **bloqueante** mientras el coordinador no vuelve. El **3PC** (Three-Phase Commit) o los protocolos de consenso (Paxos, Raft) reducen ese bloqueo, pero son mucho más complejos.

### 🔥 ¿Por qué la bitácora está en La Paz?
> Porque La Paz es el nodo central de **auditoría**. La decisión del coordinador debe guardarse de forma **durable antes** de la fase 2: si el coordinador se cae, la recuperación necesita saber qué se decidió.

### ¿Usan 2PC para todo?
> No, solo para los traspasos, que son la única operación que modifica **dos nodos a la vez**. Las ventas son locales y usan transacciones normales. El 2PC tiene costo (más mensajes y bloqueos más largos), así que solo se usa donde es necesario.

---

## 6. Concurrencia

### ⭐ ¿Qué pasa si dos traspasos sacan el mismo producto a la vez?
> El coordinador usa `SELECT ... FOR UPDATE`, que **bloquea la fila** del inventario. El segundo traspaso espera, luego lee el stock **ya actualizado** y continúa. No hay actualización perdida (prueba 12).

### ¿Cómo evitan stock negativo?
> Con dos controles: el coordinador verifica el stock antes de restar, y la tabla tiene `CHECK (stock_actual >= 0)`. Aunque alguien se saltara el coordinador, la base de datos lo rechazaría.

### 🔥 ¿Y un interbloqueo (deadlock) distribuido?
> Ocurre, por ejemplo, si un traspaso SC→BE y otro BE→SC bloquean filas en orden cruzado. **Ningún nodo lo detecta solo**, porque cada uno ve únicamente su parte de la espera.
> Lo resolvemos con **detección por tiempo de espera** (*timeout*): el coordinador usa `lock_timeout = 20s`. Si un bloqueo tarda más, la transacción global se aborta con ROLLBACK en todos los nodos y se informa *"Tiempo de espera de bloqueo agotado (posible interbloqueo distribuido)"*. Es la técnica más usada en sistemas distribuidos reales, porque construir el grafo global de esperas es caro.

### ¿Qué pasa con las sesiones que quedan abiertas cuando un nodo se desconecta?
> Configuramos `tcp_keepalives_*` (detecta una conexión muerta en unos 25 s) e `idle_in_transaction_session_timeout` (5 min). Así PostgreSQL libera los bloqueos de las sesiones abandonadas y no quedan filas bloqueadas para siempre.

---

## 7. Infraestructura (Docker)

### ⭐ ¿Por qué Docker?
> El enunciado lo propone. Docker permite tener **6 servidores aislados** en una sola computadora, cada uno con su red, su disco y su configuración, y desplegarlos con un comando (`docker compose up`). En producción, cada contenedor iría en un servidor físico de cada departamento con la misma configuración.

### ¿Qué es un contenedor? ¿Es lo mismo que una máquina virtual?
> No. Una máquina virtual emula todo un computador con su propio sistema operativo. Un contenedor comparte el núcleo del sistema pero **aísla** procesos, red y disco. Es mucho más liviano: los 6 nodos arrancan en segundos.

### ¿Cómo simulan la caída de red?
> Con `docker network disconnect`, que saca al contenedor de la red `bolivia_red`. El nodo **sigue encendido** pero aislado, igual que un corte del enlace de una sucursal. Es más realista que apagarlo.

### ¿Dónde se configura cada nodo?
> En `docker-compose.yml`: cada nodo tiene variables como `NODO_ID` y `NODO_DEPTOS` (los departamentos que acepta). El script `00_init_nodo.sh` las usa para crear el esquema y los `CHECK` de fragmentación.

### 🔥 ¿Los datos se pierden si apago la computadora?
> No. Cada nodo guarda sus datos en un **volumen** de Docker (`datos_nodo1`…`datos_nodo6`) que persiste. Solo se borran con `docker compose down -v` (lo que hace `.\demo.ps1 reiniciar`).

---

## 8. Implementación (disparadores, procedimientos y scripts)

### ⭐ ¿Dónde usan disparadores (triggers)?
> `trg_catalogo_solo_lectura`, en los nodos 2 a 6: impide modificar la réplica del catálogo. El proceso de replicación no dispara el trigger, pero los usuarios sí.

### ⭐ ¿Dónde usan procedimientos almacenados?
> - `registrar_venta()`: venta local completa (valida cliente, precio y stock, descuenta inventario e inserta venta y detalle). Es la base de la autonomía local.
> - `resumen_ventas_por_nodo()` y `ventas_nacionales_disponibles()`: consultas globales tolerantes a fallos.

### ¿Dónde están los scripts DDL y DML?
> En `scripts/`: `01_esquema_local.sql` y `02_nodo_central.sql` (DDL), `03_datos_prueba.sql` (DML de carga), `04_fdw_vistas.sql` (postgres_fdw y vistas), `05_clientes_financiero.sql` y `06_mas_ventas.sql` (ampliación).

### ¿Cómo generaron los 50.000 registros?
> Con `generate_series` de PostgreSQL, en cada nodo y sobre sus propios datos. Cada nodo genera sus clientes, almacenes, inventario, ventas y detalle de venta, y luego se calcula el `total_bs` de cada venta.

---

## 9. Escalabilidad y ampliación

### ⭐ ¿El proyecto se puede ampliar o es solo para 50.000 ventas?
> **Se puede ampliar**, y lo demostramos en vivo:
> ```powershell
> # Cargar 100000 ventas nuevas en Santa Cruz (prueba de escalabilidad)
> .\demo.ps1 mas-ventas santacruz 100000
> ```
> Resultado medido: **100.000 ventas nuevas (unos 200.000 detalles) en ~11 segundos** en Santa Cruz. Después, con **150.000 ventas** en total, la consulta nacional agregada desde La Paz tardó **~0,5 s** y la consulta solo de Beni **~0,3 s**, porque gracias a la eliminación de fragmentos no toca Santa Cruz.

### ¿Hasta cuánto se puede crecer?
> - **Datos:** cada nodo tiene un rango de ~9 millones de IDs para registros nuevos. PostgreSQL maneja tablas de cientos de millones de filas. El límite real es el disco de cada nodo.
> - **Más carga en un departamento:** como los datos están fragmentados, el crecimiento de Santa Cruz no afecta a los demás nodos (cada uno trabaja con lo suyo).
> - **Nuevo nodo** (por ejemplo, separar Potosí de Oruro): añadir un servicio en `docker-compose.yml` con su `NODO_DEPTOS`, ajustar el `CHECK` de Oruro, añadir el servidor en `04_fdw_vistas.sql` y una rama al `UNION ALL`, y crear su suscripción al catálogo. Es **escalabilidad horizontal**: más capacidad añadiendo nodos.
> - **Nuevas tablas** (empleados, proveedores, facturas): se aplican los mismos criterios. Si son locales, fragmentación por departamento; si se leen en todas partes y cambian poco, replicación.

### 🔥 ¿Qué cambiarían para producción real?
> - Contraseñas en un gestor de secretos, no en el `docker-compose.yml`.
> - Conexiones cifradas (SSL) entre nodos.
> - Copias de seguridad automáticas por nodo (`pg_dump` / `pgBackRest`).
> - Una **réplica de respaldo de La Paz**, porque hoy es punto único de fallo para consultas nacionales, catálogo y bitácora 2PC.
> - Monitoreo (Prometheus/Grafana).
> - Registro global de clientes por NIT.

---

## 10. Preguntas "trampa" y limitaciones (responde con honestidad)

Reconocer las limitaciones y saber cómo se resolverían **suma puntos**: demuestra que entiendes el sistema.

### 🔥 ¿Cuál es el punto débil de su diseño?
> **La Paz.** Si se cae, los nodos regionales siguen vendiendo (autonomía local), pero no hay consultas nacionales, cambios de catálogo ni traspasos, porque la bitácora del coordinador está ahí. Es una decisión de diseño: el enunciado define La Paz como nodo central administrativo. La mejora sería una réplica en espera (*standby*) de La Paz.

### 🔥 ¿Por qué no usaron CockroachDB o Citus, que ya traen todo hecho?
> Porque ocultan la distribución: fragmentan y replican automáticamente. Con PostgreSQL + postgres_fdw **implementamos cada mecanismo explícitamente** (fragmentos con `CHECK`, vistas de reconstrucción, replicación por publicación/suscripción y 2PC con coordinador propio), y podemos mostrar cada uno. Para una materia de BDD eso es más valioso.

### 🔥 ¿El 2PC es "de verdad" o es un script que simula?
> Es real: usa el 2PC **nativo** de PostgreSQL. `PREPARE TRANSACTION` escribe la transacción preparada en el disco del nodo; sobrevive aunque se reinicie y aparece en `pg_prepared_xacts`. El programa en Python solo cumple el rol de **coordinador**: envía los mensajes y toma la decisión global.

### 🔥 Si todo corre en una sola computadora, ¿es realmente distribuido?
> Lógicamente sí: son 6 servidores independientes que **no comparten memoria ni disco** y se comunican **solo por la red** (TCP/IP), cada uno con su IP. Para pasar a servidores físicos solo cambian las direcciones en la configuración; el diseño y el código son los mismos.

---

## Chuleta rápida (para repasar 5 minutos antes)

| Concepto | Nuestro proyecto en una frase |
|---|---|
| Fragmentación horizontal | VENTAS por `departamento_id`, con `CHECK` en cada nodo |
| Fragmentación vertical | CLIENTES: públicos en cada nodo, financieros solo en La Paz |
| Fragmentación mixta | Datos públicos de clientes: vertical + horizontal |
| Fragmentación derivada | DETALLE_VENTA sigue a VENTAS; INVENTARIO sigue a ALMACENES |
| Reconstrucción | UNION ALL (horizontal) y JOIN (vertical) en vistas |
| Replicación | Catálogo: total, asíncrona, copia primaria en La Paz |
| Transparencia | postgres_fdw + vista `ventas_nacionales` |
| Optimización | Eliminación de fragmentos + push-down (`Remote SQL`) |
| Autonomía local | Beni vende aislado con `registrar_venta()` |
| 2PC | PREPARE → votación → COMMIT/ROLLBACK PREPARED |
| Rollback automático | Beni cae → ROLLBACK PREPARED en Santa Cruz |
| Recuperación | Bitácora en La Paz + `recuperar` |
| Concurrencia | `SELECT ... FOR UPDATE` + `lock_timeout` |
| Escalabilidad | `mas-ventas`: +100.000 ventas en ~11 s |
