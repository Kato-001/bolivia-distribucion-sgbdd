# Defensa del proyecto: exposición y preguntas

La defensa tiene dos momentos:

1. **Exposición (Parte 1):** nosotros explicamos **cómo hicimos cada escenario y cómo funciona**, mostrándolo en vivo.
2. **Preguntas (Parte 2):** con lo que expusimos, el ingeniero pregunta.

Este documento sigue ese orden. Quién expone cada escenario está en [DEFENSA_POR_INTEGRANTE.md](DEFENSA_POR_INTEGRANTE.md).

> **Consejo:** no memorices palabra por palabra. Entiende la idea y explícala con tus palabras. **Mostrar convence más que explicar:** cada escenario tiene su comando.

**Antes de empezar:** Docker Desktop abierto, `.\demo.ps1 reiniciar` (si hay datos de prácticas; pide un usuario ADMIN), `.\demo.ps1 login sergio` y `.\demo.ps1 estado` para comprobar que los 6 nodos están en línea. Opcional: `.\demo.ps1 panel` para tener la página web de monitoreo abierta en una pantalla.

---

# PARTE 1 — Exposición: cómo hicimos cada escenario y cómo funciona

## Mapa de la exposición

Los escenarios siguen el enunciado y la rúbrica de evaluación:

| # | Escenario | Requisito del enunciado | Criterio de la rúbrica |
|---|---|---|---|
| 0 | Introducción: problema y solución | Enunciado y contexto | — |
| 1 | 6 nodos en Docker | Fase 2: despliegue | Documentación técnica (5 %) |
| 2 | Carga de 50.000 ventas | Fase 2: datos de prueba | Documentación técnica |
| 3 | Fragmentación horizontal y derivada | A.1 | Diseño y fragmentación (25 %) |
| 4 | Fragmentación vertical y mixta | A.2 | Diseño y fragmentación (25 %) |
| 5 | Replicación total del catálogo | B.1 | Autonomía y transparencia (25 %) |
| 6 | Transparencia: `Ventas_Nacionales` y optimización | B.2 | Autonomía y transparencia |
| 7 | JOIN distribuido (cliente en La Paz + ventas en Tarija) | Fase 3 | Autonomía y transparencia |
| 8 | Caída de red y autonomía local | Fase 3 | Autonomía y transparencia + Demostración (20 %) |
| 9 | Consistencia eventual del catálogo | Fase 3 | Autonomía y transparencia |
| 10 | Traspaso con 2PC (Santa Cruz → Beni) | C.1 | Transacciones y concurrencia (25 %) |
| 11 | Beni se cae a mitad → ROLLBACK automático | C.1 | Transacciones + Demostración |
| 12 | Recuperación de transacciones en duda (extra) | C.1 (ACID) | Transacciones y concurrencia |
| 13 | Concurrencia e interbloqueo | C (Concurrencia) | Transacciones y concurrencia |
| 14 | Escalabilidad (extra) | — | Demostración |

Cada escenario tiene cuatro partes: **qué pide el enunciado**, **cómo lo hicimos**, **cómo funciona** y **cómo lo demostramos**.

---

## Escenario 0 — Introducción (1 minuto)

> "BoliviaDistribución tiene centros en los 9 departamentos y una base de datos **centralizada**: si se corta el enlace con La Paz, una sucursal no puede vender, y cada venta viaja por la red. Lo migramos a una **Base de Datos Distribuida** de **6 nodos PostgreSQL 16**, uno por región, desplegados con **Docker**.
> Cada nodo guarda los datos que genera (fragmentación), tiene una copia local del catálogo (replicación) y puede trabajar solo si se corta la red (autonomía local). Desde La Paz, un analista consulta todo como si fuera una sola base (transparencia), y los traspasos de mercadería entre departamentos usan el **Compromiso en Dos Fases (2PC)** para que nunca queden a medias."

---

## Escenario 1 — Seis nodos en Docker

**Qué pide el enunciado:** desplegar los nodos con contenedores o entornos virtualizados (Fase 2).

**Cómo lo hicimos:**
- `docker-compose.yml` define **6 contenedores PostgreSQL 16**: `nodo1_lapaz`, `nodo2_santacruz`, `nodo3_cochabamba`, `nodo4_tarija` (TJ + CH), `nodo5_oruro` (OR + PO) y `nodo6_beni` (BE + PA).
- Cada uno tiene su **IP** en la red `bolivia_red`, su **disco** (volumen `datos_nodoN`) y sus **variables**: `NODO_ID`, `NODO_DEPTOS` (los departamentos que acepta) y `NODO_VENTAS` (cuántas ventas de prueba genera).
- Parámetros del motor: `wal_level=logical` (para replicar), `max_prepared_transactions=50` (para el 2PC) y *keepalives* (para detectar nodos caídos).

**Cómo funciona:**
1. `.\demo.ps1 iniciar` ejecuta `docker compose up`.
2. La primera vez que arranca cada nodo, `00_init_nodo.sh` lee sus variables y crea su esquema con `01_esquema_local.sql`. En La Paz, además, ejecuta `02_nodo_central.sql`.
3. Cuando los 6 están *healthy*, el contenedor `configurador` ejecuta `configurar.sh`: suscripciones, carga de datos, postgres_fdw y vistas.

**Cómo lo demostramos:**
```powershell
# Ver los 6 contenedores (servidores) y su estado: deben decir "Up (healthy)"
docker compose ps
# Ver si los 6 nodos están en línea y cuántas ventas tiene cada uno
.\demo.ps1 estado
```

---

## Escenario 2 — Carga de 50.000 ventas

**Qué pide el enunciado:** mínimo 50.000 registros de ventas distribuidos entre los departamentos (Fase 2).

**Cómo lo hicimos:** `03_datos_prueba.sql` se ejecuta **en cada nodo**, sobre sus propios datos, usando `generate_series`. Los volúmenes siguen el rol de cada nodo en el enunciado:

| Nodo | Ventas | Clientes |
|---|---|---|
| La Paz | 11.000 | 400 |
| Santa Cruz (alto volumen) | 15.000 | 400 |
| Cochabamba | 10.000 | 400 |
| Tarija + Chuquisaca | 6.000 | 800 |
| Oruro + Potosí | 5.000 | 800 |
| Beni + Pando (bajo ancho de banda) | 3.000 | 800 |
| **Total** | **50.000** | **3.600** |

Además: 200 productos en el catálogo, un almacén por departamento con stock de los 200 productos, y de 1 a 3 productos por venta (unos 100.000 detalles).

**Cómo funciona:** se crean los clientes, los almacenes y el inventario; luego las ventas (fecha al azar en 2026) y su detalle (`subtotal = cantidad × precio`). Al final, un `UPDATE` calcula `total_bs` de cada venta como la suma de su detalle.

**Cómo lo demostramos:**
```powershell
# Ventas y monto por departamento, con datos de los 6 servidores
.\demo.ps1 sql lapaz "SELECT departamento_id, count(*) AS ventas, sum(total_bs) AS total_bs FROM ventas_nacionales GROUP BY 1 ORDER BY 1;"
```

---

## Escenario 3 — Fragmentación horizontal (VENTAS y DETALLE_VENTA)

**Qué pide el enunciado:** VENTAS y DETALLE_VENTA fragmentadas por `departamento_id`: las ventas de Santa Cruz en el Nodo 2, las de Cochabamba en el Nodo 3, etc. INVENTARIO derivado del almacén.

**Cómo lo hicimos:**
- **VENTAS (horizontal primaria):** FV<sub>i</sub> = σ<sub>departamento_id ∈ deptos(i)</sub>(VENTAS). Cada nodo tiene la tabla con `CONSTRAINT chk_fragmento_ventas CHECK (departamento_id IN (...))`: en Santa Cruz solo `'SC'`, en Tarija `'TJ','CH'`.
- **DETALLE_VENTA (horizontal derivada):** DETALLE<sub>i</sub> = DETALLE_VENTA ⋉ VENTAS<sub>i</sub>. No necesita `departamento_id`: su **clave foránea local** a `ventas` obliga a que cada detalle esté en el nodo de su venta.
- **ALMACENES e INVENTARIO:** ALMACENES con el mismo `CHECK`; INVENTARIO derivado por su clave foránea a `almacenes`.
- **ID únicos sin coordinación:** cada nodo genera sus ID en su rango (nodo × 10.000.000). Santa Cruz empieza en 20.000.001 y Beni en 60.000.001.

**Cómo funciona:** cuando alguien inserta una venta, el motor del nodo revisa el `CHECK`. Si el departamento no es suyo, **rechaza** la fila. La regla está en la base de datos, no en la aplicación.

**Cómo lo demostramos** (Prueba 2):
```powershell
# Contar las ventas guardadas en Santa Cruz, por departamento (fragmentación horizontal)
.\demo.ps1 sql santacruz "SELECT departamento_id, count(*) FROM ventas GROUP BY departamento_id;"
# Intentar guardar una venta de La Paz en Santa Cruz (DEBE dar error: fragmentación)
.\demo.ps1 sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);"
```
Debe aparecer solo `SC` y luego el error `violates check constraint "chk_fragmento_ventas"`.

**Frase clave:** "Se cumplen las tres reglas: **completitud** (los 9 departamentos tienen nodo), **disyunción** (el `CHECK` impide que una venta esté en dos nodos) y **reconstrucción** (la vista `ventas_nacionales` las une)."

---

## Escenario 4 — Fragmentación vertical y mixta (CLIENTES)

**Qué pide el enunciado:** datos públicos del cliente en los nodos locales; crédito, saldo y límites **solo en La Paz**, por seguridad y auditoría.

**Cómo lo hicimos:**
- **FC1** = π<sub>id_cliente, nit_ci, razon_social, telefono, direccion, departamento_id</sub>(CLIENTES) → tabla `clientes_datos_generales` en los 6 nodos, **además fragmentada horizontalmente** por departamento (fragmentación **mixta**).
- **FC2** = π<sub>id_cliente, limite_credito, saldo_pendiente, calificacion_riesgo, estado_credito</sub>(CLIENTES) → tabla `clientes_financiero` que **solo existe en La Paz**.
- `id_cliente` está en los dos fragmentos para poder reconstruir.
- **Reconstrucción:** CLIENTES = FC1 ⋈ FC2 con la vista `clientes_completos` en La Paz.

**Cómo funciona:** una sucursal factura con los datos públicos que tiene localmente. Los datos financieros no existen en su servidor, así que **no pueden filtrarse** desde allí. El analista de La Paz ve el cliente completo con la vista.

**Cómo lo demostramos** (Prueba 3):
```powershell
# Buscar datos financieros en Beni (DEBE dar error: solo están en La Paz)
.\demo.ps1 sql beni "SELECT * FROM clientes_financiero LIMIT 1;"
# Unir datos públicos + financieros del cliente: CLIENTES = FC1 ⋈ FC2
.\demo.ps1 sql lapaz "SELECT id_cliente, razon_social, departamento_id, limite_credito, estado_credito FROM clientes_completos WHERE departamento_id = 'BE' LIMIT 5;"
```
En Beni aparece `relation "clientes_financiero" does not exist`; en La Paz, los clientes de Beni con su crédito.

---

## Escenario 5 — Replicación total del catálogo

**Qué pide el enunciado:** PRODUCTOS_CATALOGO replicado en **todos los nodos**, con replicación **asíncrona** por publicación/suscripción desde La Paz.

**Cómo lo hicimos:**
- En La Paz: `CREATE PUBLICATION pub_catalogo FOR TABLE productos_catalogo` (es la **copia primaria**).
- En cada nodo 2 a 6: `CREATE SUBSCRIPTION sub_catalogo_<nodo> ... PUBLICATION pub_catalogo` (lo hace `configurar.sh`).
- En los nodos 2 a 6, el disparador `trg_catalogo_solo_lectura` impide que un usuario modifique la copia. Así no hay conflictos.

**Cómo funciona:**
1. Al crear la suscripción, el nodo copia los 200 productos.
2. Después, cada cambio en La Paz queda en su registro de cambios (WAL) y se envía a los suscriptores.
3. Cada suscriptor tiene un **replication slot** en La Paz que recuerda hasta dónde recibió. Si está desconectado, La Paz le guarda los cambios.
4. Cada venta lee el precio de la copia local: **cero tráfico de red** para vender.

**Cómo lo demostramos** (Prueba 4):
```powershell
# Contar los productos de la copia del catálogo en Oruro (replicación total)
.\demo.ps1 sql oruro "SELECT count(*) FROM productos_catalogo;"
# Intentar cambiar un precio en la copia de Beni (DEBE dar error: réplica de solo lectura)
.\demo.ps1 sql beni "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;"
# Ver si las 5 réplicas del catálogo están al día (bytes pendientes)
.\demo.ps1 sql lapaz "SELECT * FROM estado_replicacion;"
```

---

## Escenario 6 — Transparencia: `SELECT * FROM Ventas_Nacionales`

**Qué pide el enunciado:** que un analista en La Paz ejecute `SELECT * FROM Ventas_Nacionales` sin saber cómo están distribuidos los datos.

**Cómo lo hicimos:**
- **postgres_fdw** en La Paz: un servidor remoto por nodo (`srv_nodo2` … `srv_nodo6`), e `IMPORT FOREIGN SCHEMA` para ver sus tablas como **tablas foráneas** en los esquemas `nodo2` … `nodo6`.
- **Vistas distribuidas** que reconstruyen las relaciones globales con `UNION ALL`: `ventas_nacionales`, `detalle_venta_nacional`, `clientes_nacionales`, `clientes_completos` e `inventario_nacional`.
- **`CHECK` en las tablas foráneas**, para que el optimizador sepa qué departamentos tiene cada nodo.
- **Procedimientos tolerantes a fallos:** `resumen_ventas_por_nodo()` y `ventas_nacionales_disponibles()`, que siguen funcionando si un nodo está caído y avisan cuál falta.

**Cómo funciona:**
1. El analista consulta `ventas_nacionales`.
2. PostgreSQL abre la vista: es la unión de la tabla local de La Paz y 5 tablas foráneas.
3. Para cada tabla foránea, postgres_fdw envía una consulta SQL al nodo remoto por la red y recibe las filas.
4. **Optimización:** si hay `WHERE departamento_id = 'SC'`, los `CHECK` permiten **descartar** los otros 5 nodos (eliminación de fragmentos). El filtro se ejecuta **en el nodo remoto** (*push-down*), así que solo viajan las filas necesarias.

**Cómo lo demostramos** (Pruebas 5 y 5B):
```powershell
# Contar todas las ventas del país con una sola consulta (transparencia)
.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales;"
# Ver el plan de la consulta y el SQL que se envía al nodo remoto (push-down)
.\demo.ps1 sql lapaz "EXPLAIN (VERBOSE, COSTS OFF) SELECT id_venta, total_bs FROM ventas_nacionales WHERE departamento_id = 'SC' AND total_bs > 500;"
```
El plan muestra **un solo** `Foreign Scan on nodo2.ventas` y la línea `Remote SQL: ... WHERE ((total_bs > 500)) AND ((departamento_id = 'SC'))`.

---

## Escenario 7 — JOIN distribuido (clientes en La Paz + ventas en Tarija)

**Qué pide el enunciado:** consultas distribuidas con JOIN entre nodos, por ejemplo unir datos del cliente en La Paz con ventas en Tarija (Fase 3).

**Cómo lo hicimos:** la vista `ventas_tarija_con_credito` une tres fragmentos en dos nodos:
- `nodo4.ventas` y `nodo4.clientes_datos_generales`, que están en **Tarija**;
- `clientes_financiero`, que está en **La Paz**.

**Cómo funciona:** postgres_fdw trae de Tarija las ventas con su cliente (ese JOIN se puede resolver en Tarija, porque las dos tablas están allí). Luego La Paz las une con el fragmento financiero local usando `id_cliente`.

**Cómo lo demostramos** (Prueba 6):
```powershell
# JOIN distribuido: ventas de Tarija + crédito que está en La Paz, agrupado por riesgo
.\demo.ps1 sql lapaz "SELECT calificacion_riesgo, count(*) AS ventas, sum(total_bs) AS total_bs FROM ventas_tarija_con_credito GROUP BY 1 ORDER BY 1;"
```

---

## Escenario 8 — Caída de red y autonomía local

**Qué pide el enunciado:** desconectar artificialmente Beni u Oruro y demostrar que los demás nodos siguen operando con autonomía local (Fase 3).

**Cómo lo hicimos:**
- `.\demo.ps1 cortar beni` ejecuta `docker network disconnect`: Beni **sigue encendido**, pero sin red, como una sucursal que perdió su enlace.
- La función `registrar_venta()` hace una venta completa **solo con datos locales**: cliente local, precio de la copia del catálogo, inventario local con `FOR UPDATE`, venta y detalle.

**Cómo funciona:**
- **Los otros nodos** siguen vendiendo: no dependen de Beni.
- **Beni** también sigue vendiendo: todo lo que necesita está en su servidor.
- **La Paz:** `ventas_nacionales` falla, porque falta un fragmento (es mejor que dar un total incompleto sin avisar). `resumen_ventas_por_nodo()` muestra a Beni como `SIN CONEXION` y da los demás totales. Las consultas que no necesitan a Beni (`WHERE departamento_id = 'SC'`) funcionan normalmente.
- **Al reconectar**, las ventas que Beni hizo aislado aparecen de inmediato en La Paz, porque la vista las consulta en el momento.

**Cómo lo demostramos** (Prueba 7):
```powershell
# Simular que se corta el internet de Beni (sigue encendido, pero aislado)
.\demo.ps1 cortar beni
# Ver qué nodos responden desde La Paz: Beni debe aparecer SIN CONEXION
.\demo.ps1 sql lapaz "SELECT * FROM resumen_ventas_por_nodo();"
# Registrar una venta local en Santa Cruz (usa solo datos de ese nodo)
.\demo.ps1 venta santacruz
# Registrar una venta local en Beni (funciona aunque esté aislado)
.\demo.ps1 venta beni
# Devolver Beni a la red
.\demo.ps1 reconectar beni
```

---

## Escenario 9 — Consistencia eventual del catálogo

**Qué pide el enunciado:** pruebas de consistencia eventual o fuerte al actualizar el catálogo desde La Paz (Fase 3).

**Cómo lo hicimos:** elegimos **consistencia eventual**, con replicación asíncrona. La Paz confirma el cambio sin esperar a los nodos, y cada nodo lo recibe cuando puede.

**Cómo funciona:**
1. Con Beni aislado, se cambia un precio en La Paz.
2. Los nodos conectados lo reciben en menos de un segundo. Beni sigue con el precio anterior: **las copias son distintas por un tiempo**.
3. Su replication slot guarda el cambio en La Paz.
4. Al reconectar, Beni recibe lo pendiente y **todas las copias quedan iguales**.

**Cómo lo demostramos** (Prueba 8):
```powershell
# Simular que se corta el internet de Beni (sigue encendido, pero aislado)
.\demo.ps1 cortar beni
# Cambiar el precio del producto 10 a Bs 99.90 en La Paz y ver cómo llega a los demás nodos
.\demo.ps1 catalogo 10 99.90
# Devolver Beni a la red
.\demo.ps1 reconectar beni
# Ver el precio del producto 10 en Beni (unos segundos después ya debe decir 99.90)
.\demo.ps1 sql beni "SELECT id_producto, precio_unitario FROM productos_catalogo WHERE id_producto = 10;"
```

**Frase clave:** "Elegimos eventual porque un precio desactualizado unos minutos es aceptable, pero que Beni **no pueda vender** porque no responde a La Paz no lo es. Con consistencia fuerte, si Beni se cae, La Paz no podría cambiar ningún precio."

---

## Escenario 10 — Traspaso de inventario con 2PC (Santa Cruz → Beni)

**Qué pide el enunciado:** una transacción distribuida para transferir inventario entre almacenes de distintos departamentos, con ACID garantizado por **2PC** o mecanismos nativos del motor.

**Cómo lo hicimos:**
- Usamos el **2PC nativo de PostgreSQL**: `PREPARE TRANSACTION`, `COMMIT PREPARED` y `ROLLBACK PREPARED`.
- El **coordinador** es un programa en Python (`coordinador/coordinador_2pc.py`) que corre en su propio contenedor.
- Guarda cada paso en la **bitácora** `coordinador_2pc_log` de La Paz.
- Cada nodo registra el movimiento en su tabla `traspasos` (SALIDA o ENTRADA) con el mismo **gid**, el identificador global de la transacción.

**Cómo funciona:**
1. **Inicio:** se registra el traspaso en la bitácora (`INICIADO`).
2. **Ejecución:** en Santa Cruz, `BEGIN`, se lee el stock con `SELECT ... FOR UPDATE` (bloquea la fila), se verifica que alcance y se resta. En Beni, `BEGIN` y se suma al stock. Nada está confirmado todavía.
3. **Fase 1 — votación:** `PREPARE TRANSACTION 'gid'` en los dos nodos. Cada uno guarda la transacción en disco y **vota SÍ**.
4. **Decisión:** si los dos votaron SÍ, se registra `DECISION_COMMIT` en la bitácora **antes** de seguir.
5. **Fase 2 — confirmación:** `COMMIT PREPARED 'gid'` en los dos (`COMPLETADO`).

**Cómo lo demostramos** (Prueba 9):
```powershell
# Traspaso 2PC: mover 5 unidades del producto 10 de Santa Cruz a Beni
.\demo.ps1 traspaso SC BE 10 5
# Ver la bitácora del coordinador 2PC (guardada en La Paz)
.\demo.ps1 sql lapaz "SELECT gid, origen, destino, cantidad, estado FROM coordinador_2pc_log ORDER BY creado DESC LIMIT 3;"
```
La salida del coordinador muestra cada fase en colores, y al final Santa Cruz −5 y Beni +5.

---

## Escenario 11 — Beni se cae a mitad del traspaso → ROLLBACK automático en Santa Cruz

**Qué pide el enunciado:** si Beni pierde conexión a mitad del traspaso, el sistema hace **rollback automático en Santa Cruz**.

**Cómo lo hicimos:** `.\demo.ps1 caida-traspaso` lanza un traspaso SC → BE de 25 unidades con una pausa de 12 segundos antes de la fase 1, y a los 8 segundos **corta la red de Beni** automáticamente.

**Cómo funciona:**
1. Santa Cruz ya restó el stock (sin confirmar) y Beni ya lo sumó (sin confirmar).
2. Se corta Beni. En la fase 1, el coordinador envía `PREPARE` a Santa Cruz, que vota SÍ, y luego a Beni, que **no responde** (en unos 4 segundos lo detecta por `tcp_user_timeout`).
3. Como **no todos votaron SÍ**, la decisión global es **ABORTAR**: `ROLLBACK PREPARED` en Santa Cruz. La bitácora queda en `ABORTADO`.
4. En Beni, la transacción nunca se preparó: al perder la sesión, PostgreSQL **la descarta sola**.
5. Resultado: el stock de Santa Cruz **no cambió** y no queda ninguna transacción pendiente.

**Cómo lo demostramos** (Prueba 10):
```powershell
# Prueba automática: Beni se cae a mitad del traspaso -> ROLLBACK en Santa Cruz
.\demo.ps1 caida-traspaso
```
Al final se ve el stock de Santa Cruz igual que al inicio, `pg_prepared_xacts` vacío y la bitácora con estado `ABORTADO`.

---

## Escenario 12 — Recuperación de transacciones en duda (punto extra)

**Qué cubre:** el caso más difícil del 2PC: Beni se cae **después de votar SÍ**.

**Cómo lo hicimos:** el coordinador tiene la opción `--pausa-commit`, que se detiene **entre** la decisión y la fase 2. También tiene el comando `recuperar`.

**Cómo funciona:**
1. Los dos nodos votaron SÍ y la bitácora dice `DECISION_COMMIT`.
2. Se corta Beni: Santa Cruz confirma, pero Beni no recibe el `COMMIT PREPARED`. La bitácora queda en `PENDIENTE_COMMIT`.
3. La transacción de Beni queda **en duda**, guardada en disco (`pg_prepared_xacts`), con sus bloqueos. Beni **no puede decidir solo**: prometió confirmar.
4. Al reconectar, `recuperar` busca transacciones preparadas en los 6 nodos, consulta la **bitácora** y aplica la decisión: COMMIT si se decidió confirmar, ROLLBACK si no (**presunción de aborto**).

**Cómo lo demostramos** (Prueba 11, dos terminales):
```powershell
# TERMINAL 1 - Traspaso 2PC con pausa ENTRE la fase 1 y la fase 2 (para probar la recuperación)
docker compose run --rm coordinador traspaso --origen SC --destino BE --producto 20 --cantidad 7 --pausa-commit 15
```
```powershell
# TERMINAL 2 - Cuando aparezca "ambos nodos estan PREPARADOS": cortar la red de Beni
.\demo.ps1 cortar beni
# Ver la transacción en duda guardada en el disco de Beni
.\demo.ps1 sql beni "SELECT gid, prepared FROM pg_prepared_xacts;"
# Devolver Beni a la red
.\demo.ps1 reconectar beni
# Completar las transacciones 2PC que quedaron en duda tras una caída
.\demo.ps1 recuperar
```

---

## Escenario 13 — Concurrencia e interbloqueo

**Qué pide el enunciado:** manejo de concurrencia en transacciones entre departamentos, **sin inconsistencias**.

**Cómo lo hicimos:**
- **Bloqueo de fila:** el coordinador lee el stock con `SELECT ... FOR UPDATE`. La fila queda bloqueada hasta el COMMIT o ROLLBACK PREPARED.
- **Integridad:** `CHECK (stock_actual >= 0)` en el inventario, por si alguien se saltara el coordinador.
- **Interbloqueo distribuido:** `lock_timeout = 20s` en cada conexión del coordinador. Si un bloqueo tarda más, se aborta todo el traspaso.
- **Sesiones abandonadas:** `idle_in_transaction_session_timeout` (5 min) libera bloqueos de conexiones perdidas.

**Cómo funciona:** dos traspasos que sacan el mismo producto de Santa Cruz se **serializan**. El segundo espera a que termine el primero y lee el stock ya descontado, así que no hay actualización perdida. Si dos traspasos cruzados (SC → BE y BE → SC) se esperan mutuamente, ningún nodo ve el ciclo completo. Por eso se resuelve por tiempo de espera.

**Cómo lo demostramos** (Prueba 12, dos terminales):
```powershell
# Ver el stock del producto 30 en los 9 departamentos
.\demo.ps1 stock 30
# TERMINAL 1 - Traspaso 2PC: mover 10 unidades del producto 30 de Santa Cruz a Beni (con pausa de 10 s)
.\demo.ps1 traspaso SC BE 30 10 10
```
```powershell
# TERMINAL 2 - De inmediato: Traspaso 2PC: mover 10 unidades del producto 30 de Santa Cruz a Cochabamba
.\demo.ps1 traspaso SC CB 30 10
# Al terminar los dos: Santa Cruz debe haber bajado exactamente 20
.\demo.ps1 stock 30
```

---

## Escenario 14 — Escalabilidad (punto extra)

**Qué cubre:** que el diseño no está limitado a 50.000 ventas.

**Cómo lo hicimos:** `06_mas_ventas.sql` agrega N ventas nuevas a un nodo usando sus secuencias (ID desde nodo × 10.000.000 + 1.000.000).

**Cómo funciona:** el crecimiento queda **dentro del nodo** que crece. Santa Cruz puede tener 10 veces más ventas sin afectar a Beni, y las consultas de un departamento solo tocan su nodo.

**Cómo lo demostramos** (Prueba 13):
```powershell
# Cargar 100000 ventas nuevas en Santa Cruz (prueba de escalabilidad)
.\demo.ps1 mas-ventas santacruz 100000
```
Resultado medido: unos 11 segundos para 100.000 ventas (unos 200.000 detalles).

---

## Cierre de la exposición (30 segundos)

> "En resumen: fragmentamos ventas y clientes según dónde se generan, replicamos el catálogo para vender sin red, ocultamos la distribución con postgres_fdw y vistas, y protegimos los traspasos con 2PC, que hace rollback automático si Beni se cae. Todo está en scripts reproducibles con un solo comando (`.\demo.ps1 iniciar`), con su documento de arquitectura y su guía de despliegue."

---

# PARTE 2 — Preguntas del ingeniero

Banco de preguntas con respuestas listas para decir en voz alta. Están agrupadas por tema y usan el vocabulario visto en clase (Tema 2).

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

### ⭐ ¿Cómo refleja su diseño el rol de cada nodo que da el enunciado?
> - **La Paz (central, auditoría y facturación central):** tiene el catálogo maestro, los datos financieros, la bitácora 2PC y las vistas nacionales.
> - **Santa Cruz (alto volumen):** es el nodo con más ventas (15.000), y ahí hicimos la prueba de escalabilidad (+100.000).
> - **Cochabamba (hub de traspasos):** el coordinador 2PC hace traspasos entre cualquier par de departamentos de nodos distintos; en la prueba 12 hay un traspaso SC → CB.
> - **Tarija, Oruro y Beni (sub-nodos):** cada uno atiende dos departamentos. Oruro tiene en el catálogo las líneas de **minería y construcción** (stock pesado). Beni, con poco ancho de banda, opera 100 % local y recibe el catálogo de forma **asíncrona** (sincronización diferida).
>
> **Limitación honesta:** el registro de importaciones y aduana de Oruro no está modelado como tabla. Se agregaría como tabla local fragmentada por departamento, igual que las ventas.

### ¿Dónde está la facturación?
> Cada venta es el documento de facturación: tiene fecha, cliente (NIT y razón social en el fragmento FC1 local, para **facturar rápido** sin red), detalle de productos y `total_bs`. La **facturación central** del enunciado es la consolidación en La Paz con `ventas_nacionales`. Si se pidiera una tabla FACTURAS aparte, se fragmentaría igual que VENTAS.

### ¿La distribución garantiza la tolerancia a fallos?
> **No.** Distribuir no basta; hacen falta mecanismos. Nosotros tenemos: consultas tolerantes a fallos (`ventas_nacionales_disponibles`), *replication slots* que guardan los cambios para los nodos caídos, 2PC con bitácora y un procedimiento de recuperación.

---

## 2. Diseño y fragmentación

### ⭐ ¿Cuál es el esquema global (modelo entidad-relación)?
> Siete entidades del enunciado: PRODUCTOS_CATALOGO, CLIENTES_DATOS_GENERALES, CLIENTES_FINANCIERO, VENTAS, DETALLE_VENTA, ALMACENES e INVENTARIO.
> - Un cliente tiene muchas ventas, y una venta tiene muchos detalles.
> - Cada detalle es de un producto.
> - INVENTARIO une almacenes y productos (clave compuesta `id_almacen, id_producto`).
> - CLIENTES_FINANCIERO es 1 a 1 con CLIENTES_DATOS_GENERALES por `id_cliente`.
>
> El diagrama y los esquemas de cada fragmento están en `docs/arquitectura.md` (secciones 3 a 5).

### ⭐ ¿Qué es la matriz CRUD y cómo es la suya?
> Indica qué operaciones (Crear, Leer, Actualizar, Eliminar) hace cada nodo sobre cada tabla:
> - **Catálogo:** CRUD solo en La Paz; los demás solo leen (R) su réplica.
> - **Clientes públicos, ventas, detalle y almacenes:** cada nodo hace CRUD de **sus** departamentos; La Paz además lee los de todos por postgres_fdw.
> - **Inventario:** CRUD local, más actualizaciones (U) por traspasos 2PC.
> - **Clientes financiero y bitácora 2PC:** CRUD exclusivo de La Paz.
>
> Está completa en `docs/arquitectura.md`, sección 9.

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

### 🔥 El enunciado dice "eventual o fuerte". ¿Cómo harían consistencia fuerte?
> En La Paz se configura `synchronous_standby_names` con las 5 suscripciones: así cada cambio de precio **espera** a que los nodos lo confirmen antes de terminar. La desventaja es que, si Beni se cae, **ningún cambio de precio** puede terminar. Por eso elegimos eventual: el catálogo cambia poco y vender con el precio anterior unos minutos es aceptable.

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

### ⭐ ¿Cómo garantizan cada propiedad ACID en el traspaso?
> - **Atomicidad:** el 2PC hace que se confirme en los dos nodos o en ninguno.
> - **Consistencia:** cada nodo valida sus reglas **antes de votar SÍ**: stock suficiente, `CHECK (stock_actual >= 0)` y claves foráneas. El total de mercadería no cambia: lo que sale de Santa Cruz entra a Beni.
> - **Aislamiento:** `SELECT ... FOR UPDATE` bloquea la fila del inventario hasta el COMMIT o ROLLBACK PREPARED; otro traspaso no puede leer un stock intermedio.
> - **Durabilidad:** `PREPARE TRANSACTION` guarda la transacción en disco (sobrevive a un reinicio), y la decisión se escribe en la bitácora de La Paz antes de la fase 2.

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

### 🔥 ¿Y si una transacción involucra tres o más departamentos?
> El protocolo es el mismo con N participantes: el coordinador envía `PREPARE` a todos y solo confirma si **todos** votan SÍ; si uno falla, ROLLBACK en todos. Nuestro programa hace traspasos entre **dos** nodos, que es lo que pide el enunciado. Internamente ya recorre una lista de participantes, así que extenderlo es agregar más nodos a esa lista. Con más participantes aumentan los mensajes (2 rondas por participante) y la probabilidad de que alguno falle.

### ¿Usan 2PC para todo?
> No, solo para los traspasos, que son la única operación que modifica **dos nodos a la vez**. Las ventas son locales y usan transacciones normales. El 2PC tiene costo (más mensajes y bloqueos más largos), así que solo se usa donde es necesario.

---

## 6. Concurrencia

### ⭐ ¿Qué pasa si dos traspasos sacan el mismo producto a la vez?
> El coordinador usa `SELECT ... FOR UPDATE`, que **bloquea la fila** del inventario. El segundo traspaso espera, luego lee el stock **ya actualizado** y continúa. No hay actualización perdida (prueba 12).

### ¿Qué nivel de aislamiento usan?
> El predeterminado de PostgreSQL, **READ COMMITTED**, más bloqueos explícitos con `SELECT ... FOR UPDATE` en las filas que se modifican. Cuando una transacción espera ese bloqueo, al continuar PostgreSQL le entrega la **versión ya actualizada** de la fila. Por eso no hay actualizaciones perdidas sin tener que usar SERIALIZABLE, que provocaría más transacciones canceladas.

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

### ⭐ ¿Funciona con los nodos en computadoras distintas?
> Sí. En el **modo red** cada integrante corre su nodo en su laptop y se conectan por una VPN (Tailscale o Radmin) o la misma WiFi. El archivo `red.env` dice la IP de cada nodo. Las suscripciones de replicación, postgres_fdw y el coordinador 2PC usan esas IP en lugar de los nombres de contenedor. El diseño y el SQL son **exactamente los mismos**. Con `.\demo.ps1 monitor`, cada laptop ve en vivo qué nodos están en línea o caídos. Una caída real se demuestra desconectando la VPN de una laptop (ver `docs/PASO_A_PASO.md`).

### ¿Cómo detectan que un nodo se cayó?
> - **El monitor** se conecta a los 6 nodos cada 3 segundos, con 2 s de espera máxima. Si no responde, lo marca CAÍDO, y en La Paz la réplica de ese nodo aparece DESCONECTADA.
> - **Las consultas:** `resumen_ventas_por_nodo()` marca el nodo `SIN CONEXION`.
> - **El coordinador 2PC** tiene límites de tiempo en cada fase (conexión 3 s, PREPARE y COMMIT 8 s). Si un participante no contesta, lo trata como un voto NO y aborta.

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

### ¿Dónde está la documentación técnica que pide la rúbrica?
> - **Manual de arquitectura:** `docs/arquitectura.md` (topología, modelo ER, fragmentos, replicación, 2PC, matriz CRUD y justificación).
> - **Scripts DDL/DML:** carpeta `scripts/`.
> - **Guía de despliegue:** `docs/PASO_A_PASO.md` (Partes 1 y 3).
> - **Guías de prueba:** `docs/PASO_A_PASO.md`.
> - **Informe** en Word y PDF.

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

## 11. Control de acceso y página web de monitoreo

Detalle completo en las Partes 2, 4 y 5 de [PASO_A_PASO.md](PASO_A_PASO.md).

### ¿Cualquiera puede usar el sistema?
> No. Solo los trabajadores registrados en la tabla `trabajadores` del nodo central (La Paz). `.\demo.ps1 iniciar` enciende primero solo La Paz, pide usuario y clave y llama a `verificar_acceso()`. Si la persona no está registrada, está dada de baja, se equivoca de clave o entra desde una computadora no autorizada, el sistema **no se inicia** y el intento queda en la tabla `accesos`.

### ¿Cómo guardan las claves?
> Cifradas con bcrypt: `crypt(clave, gen_salt('bf'))` de la extensión `pgcrypto`. Para validar se compara `crypt(clave_escrita, clave_hash) = clave_hash`; la clave original nunca se guarda.

### ¿Qué roles hay?
> ADMIN (todo), OPERADOR (opera **su** nodo: ventas, cortar/reconectar; en los demás solo lectura), COORDINADOR (traspasos 2PC y recuperación) y ANALISTA (solo lectura y auditoría). Un `CHECK` obliga a que todo OPERADOR tenga un nodo asignado.

### ¿Cómo identifican la computadora de cada trabajador?
> Cada trabajador puede tener una `ip_permitida` (la de su laptop en la VPN). Al entrar, `demo.ps1` envía las IPs de la PC y la función las compara. Además cada conexión lleva `application_name = usuario@ip`, que se ve en `pg_stat_activity` y en la página web.

### ¿Cómo funciona la página web?
> Es un servidor HTTP en Python (contenedor `bolivia_panel`). Cada 2 segundos se conecta a los 6 nodos en paralelo con un tiempo máximo de 2 s; lee ventas, clientes, catálogo, transacciones preparadas (`pg_prepared_xacts`) y conexiones (`pg_stat_activity`). Para el login usa la misma función `verificar_acceso()` de La Paz.

### ¿La caída que simula la página es real?
> Sí. Usa la API de Docker: desconecta el contenedor de la red `bolivia_red` (cortar cable) o lo detiene (apagar servidor). El nodo deja de responder de verdad: la replicación queda pendiente, las consultas FDW fallan y un traspaso 2PC hacia ese nodo hace ROLLBACK.

### ¿Si se cae La Paz, se puede entrar?
> Quien ya tiene sesión sigue trabajando en su nodo (autonomía local), pero nadie nuevo puede iniciar sesión, porque el registro está en el nodo central. Es el mismo punto débil de La Paz que ya mencionamos; la mejora sería una réplica en espera de La Paz.

### 🔥 ¿Ese control de acceso se puede saltar?
> Sí, y lo reconocemos: es una capa de **aplicación** (`demo.ps1` y la página). Alguien con Docker en la misma PC puede usar `docker exec` directo. En producción la protección se pone en el motor: un rol de PostgreSQL por trabajador con `GRANT` mínimos, `pg_hba.conf` que solo acepte las IPs de la VPN, y SSL. Lo que sí demostramos es la **autenticación centralizada y la auditoría** en un sistema distribuido.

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
| ACID en el traspaso | A: 2PC · C: `CHECK` y validación antes de votar · I: `FOR UPDATE` · D: `PREPARE` en disco + bitácora |
| Matriz CRUD | Catálogo: CRUD solo LP · Datos locales: CRUD en su nodo · Financiero y bitácora: solo LP |
| Concurrencia | `SELECT ... FOR UPDATE` + `lock_timeout` |
| Escalabilidad | `mas-ventas`: +100.000 ventas en ~11 s |
| Control de acceso | Registro `trabajadores` en La Paz + `verificar_acceso()` (bcrypt, IP, rol) + bitácora `accesos` |
| Página web | `localhost:8080`: estado de los 6 nodos cada 2 s, conexiones, y caídas reales con la API de Docker |
