# Demostración paso a paso

Guion corto para la presentación, **en orden**. Cada paso tiene el comando que copias, **qué hace** (en palabras simples) y **qué debe aparecer**.

Si necesitas más detalle de un paso, la guía completa es [GUIA_PRUEBAS.md](GUIA_PRUEBAS.md) y las preguntas del ingeniero están en [PREGUNTAS_DEFENSA.md](PREGUNTAS_DEFENSA.md).

> Escribe **un comando a la vez**. Antes de cada paso puedes escribir `cls` para limpiar la pantalla.

## ⭐ Modo presentación (recomendado): las explicaciones aparecen en la terminal

En vez de copiar los comandos uno por uno, ejecuta:
```powershell
# Modo guiado: explica, ejecuta y muestra qué debe aparecer en cada paso
.\demo.ps1 presentacion
```
El script recorre los pasos de esta guía (del 2 al 28) y en cada uno muestra **en la terminal**:

```
=====================================================================
 PARTE B - FRAGMENTACION HORIZONTAL
 PASO 5: El sistema no deja romper la fragmentacion
=====================================================================

QUE HACE:
  Intenta guardar una venta de LA PAZ ('LP') en el servidor de SANTA CRUZ.

COMANDO:
  PS> .\demo.ps1 sql santacruz "INSERT INTO ventas ... VALUES ('LP',20000001,1);"

[Enter] ejecutar   [s] saltar   [q] salir
---------------------------------------------------------------------
(aquí aparece el resultado)
---------------------------------------------------------------------
DEBE APARECER:
  ERROR ... chk_fragmento_ventas. ES CORRECTO: la regla CHECK impide ...
```

| Tecla | Qué hace |
|---|---|
| **Enter** | Ejecuta el paso |
| **s** + Enter | Salta el paso |
| **q** + Enter | Sale de la presentación |

**Empezar desde un paso concreto** (por ejemplo, si se cortó la presentación):
```powershell
# Modo guiado desde el paso 15
.\demo.ps1 presentacion 15
```
Los números coinciden con esta guía. Los sub-pasos se escriben así: `4b`, `6b`, `6c`, `11b`, `27b`.

> Los pasos 10 y 14 (abrir y cerrar la consola `psql`) no están en el modo presentación, porque ahí las consultas se ejecutan directamente. Los pasos opcionales 29 y 30 se hacen a mano.

## Escribir comentarios a mano en la terminal

Si prefieres escribir los comandos tú mismo, puedes poner **comentarios** para que el ingeniero vea qué estás probando. Un comentario **no se ejecuta**, solo se muestra.

**En PowerShell** se usa `#`:
```powershell
# PASO 5: intento guardar una venta de La Paz en Santa Cruz (debe dar error)
.\demo.ps1 sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);"
```

**Dentro de la consola SQL** (`bolivia=#`) se usa `--`:
```sql
-- Ventas de todo el pais, sin saber en que servidor esta cada una
SELECT count(*) FROM ventas_nacionales;
```

Además, el comando `sql` muestra en gris la consulta que ejecuta, por ejemplo:
`[nodo2_santacruz] SQL> SELECT departamento_id, count(*) FROM ventas GROUP BY 1;`

---

## PREPARACIÓN (el día anterior)

### Paso 0 — Dejar el sistema limpio
```powershell
# BORRAR todos los datos y crear el sistema de nuevo desde cero (pide confirmar con s)
.\demo.ps1 reiniciar
```
**Qué hace:** borra todos los datos y vuelve a crear los 6 nodos desde cero, con exactamente 50.000 ventas. Primero pide **usuario y clave de un ADMIN** (`sergio` / `bolivia2026` o `admin` / `admin123`) y luego `Continuar? (s/n)`: escribe `s`.
**Debe aparecer:** al final, `SISTEMA DISTRIBUIDO LISTO.` (tarda unos 3 minutos).

---

## EL DÍA DE LA PRESENTACIÓN

### Paso 1 — Encender los nodos (con usuario y clave)
Abre **Docker Desktop** y espera a que diga *Engine running*. Luego:
```powershell
# Pide usuario y clave; si el trabajador esta registrado, enciende los 6 nodos (los datos se conservan)
.\demo.ps1 iniciar
```
**Qué hace:** primero enciende solo La Paz, donde está el registro de trabajadores, y pide **usuario y clave**. Si el trabajador no está registrado, **no entra** y La Paz se vuelve a apagar. Si está registrado, enciende los 6 servidores.
**Debe aparecer:** `ACCESO PERMITIDO. Bienvenido(a), Estaca Paco Sergio (rol ADMIN)` y al final `SISTEMA DISTRIBUIDO LISTO.`
**Usuario para presentar:** `sergio` (clave `bolivia2026`) o `admin` (clave `admin123`). La presentación guiada requiere rol ADMIN.

### Paso 1b — Abrir la página web de monitoreo (opcional, recomendado)
```powershell
# Abrir el panel web: estado de los nodos, conexiones, trabajadores y simulacion de caidas
.\demo.ps1 panel
```
**Qué hace:** abre `http://localhost:8080` en el navegador. Se entra con el mismo usuario y clave. Déjalo abierto en una pantalla: cuando cortes un nodo, se pondrá en rojo solo. Ver [PANEL_Y_ACCESO.md](PANEL_Y_ACCESO.md).

---

## PARTE A — INFRAESTRUCTURA

### Paso 2 — Ver los 6 servidores
```powershell
# Listar los 6 contenedores (servidores) y su estado
docker compose ps
```
**Qué hace:** lista los contenedores de Docker. Cada contenedor es un servidor PostgreSQL independiente.
**Debe aparecer:** 6 filas (`nodo1_lapaz` … `nodo6_beni`) con estado `Up (healthy)`.

### Paso 3 — Ver que todos responden
```powershell
# Ver si los 6 nodos están en línea y cuántas ventas tiene cada uno
.\demo.ps1 estado
```
**Qué hace:** La Paz se conecta a los 6 nodos y cuenta cuántas ventas tiene cada uno.
**Debe aparecer:** los 6 nodos **EN LINEA**; entre todos suman **50.000** ventas.

---

## PARTE B — FRAGMENTACIÓN

### Paso 4 — Cada nodo solo tiene sus ventas (horizontal)
```powershell
# Contar las ventas guardadas en Santa Cruz, por departamento (fragmentación horizontal)
.\demo.ps1 sql santacruz "SELECT departamento_id, count(*) FROM ventas GROUP BY 1;"
```
**Qué hace:** entra a Santa Cruz y cuenta sus ventas agrupadas por departamento.
**Debe aparecer:** solo `SC`. No hay ventas de otros departamentos.

```powershell
# Contar las ventas guardadas en Tarija, por departamento (fragmentación horizontal)
.\demo.ps1 sql tarija "SELECT departamento_id, count(*) FROM ventas GROUP BY 1;"
```
**Qué hace:** lo mismo en Tarija.
**Debe aparecer:** `TJ` y `CH`, porque Tarija también atiende a Chuquisaca.

### Paso 5 — El sistema no deja romper la fragmentación
```powershell
# Intentar guardar una venta de La Paz en Santa Cruz (DEBE dar error: fragmentación)
.\demo.ps1 sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);"
```
**Qué hace:** intenta guardar una venta de **La Paz** en el servidor de **Santa Cruz**.
**Debe aparecer:** `ERROR ... chk_fragmento_ventas`. **Es correcto:** la regla `CHECK` lo impide.

### Paso 6 — Clientes divididos por columnas (vertical)
```powershell
# Ver clientes de Beni: solo datos públicos (fragmentación vertical, FC1)
.\demo.ps1 sql beni "SELECT * FROM clientes_datos_generales LIMIT 3;"
```
**Qué hace:** muestra 3 clientes guardados en Beni.
**Debe aparecer:** NIT, nombre, teléfono y dirección. **No** hay datos de crédito.

```powershell
# Buscar datos financieros en Beni (DEBE dar error: solo están en La Paz)
.\demo.ps1 sql beni "SELECT * FROM clientes_financiero;"
```
**Qué hace:** busca los datos de crédito en Beni.
**Debe aparecer:** `ERROR: relation "clientes_financiero" does not exist`. **Es correcto:** esos datos solo están en La Paz.

```powershell
# Unir datos públicos + financieros del cliente: CLIENTES = FC1 ⋈ FC2
.\demo.ps1 sql lapaz "SELECT * FROM clientes_completos WHERE departamento_id='PA' LIMIT 3;"
```
**Qué hace:** desde La Paz, une los datos generales (que vienen de Beni) con los de crédito (que están en La Paz).
**Debe aparecer:** clientes de Pando con **todas** las columnas, incluido límite de crédito y riesgo.

---

## PARTE C — REPLICACIÓN

### Paso 7 — El catálogo está copiado en todos los nodos
```powershell
# Contar los productos de la copia del catálogo en Oruro (replicación total)
.\demo.ps1 sql oruro "SELECT count(*) FROM productos_catalogo;"
```
**Qué hace:** cuenta los productos que tiene guardados Oruro.
**Debe aparecer:** `200`: Oruro tiene su propia copia completa del catálogo.

### Paso 8 — La copia no se puede modificar
```powershell
# Intentar cambiar un precio en la copia de Beni (DEBE dar error: réplica de solo lectura)
.\demo.ps1 sql beni "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;"
```
**Qué hace:** intenta cambiar un precio en la copia de Beni.
**Debe aparecer:** `ERROR: El catalogo es una REPLICA de solo lectura...`. **Es correcto:** solo La Paz modifica precios (lo impide un *trigger*).

### Paso 9 — Estado de la replicación
```powershell
# Ver si las 5 réplicas del catálogo están al día (bytes pendientes)
.\demo.ps1 sql lapaz "SELECT * FROM estado_replicacion;"
```
**Qué hace:** La Paz muestra a qué nodos les envía el catálogo y si están al día.
**Debe aparecer:** 5 nodos en `streaming` con `bytes_pendientes` = `0`, es decir, todos actualizados.

---

## PARTE D — TRANSPARENCIA Y CONSULTAS DISTRIBUIDAS

### Paso 10 — Entrar a la consola de La Paz
```powershell
# Abrir la consola SQL del nodo La Paz (para salir: \q)
.\demo.ps1 psql lapaz
```
**Qué hace:** abre la consola SQL de La Paz, donde se escriben consultas directamente.
**Debe aparecer:** el cursor `bolivia=#`.

### Paso 11 — La consulta del enunciado
```sql
-- Contar todas las ventas del país con una sola consulta (transparencia)
SELECT count(*) FROM ventas_nacionales;
```
**Qué hace:** cuenta las ventas de **todo el país** con una sola consulta, sin saber en qué servidor está cada una.
**Debe aparecer:** `50000`.

```sql
-- Ventas y monto por departamento, con datos de los 6 servidores
SELECT departamento_id, count(*) AS ventas, sum(total_bs) AS total
FROM ventas_nacionales GROUP BY 1 ORDER BY 1;
```
**Qué hace:** total de ventas y monto por departamento, con datos de los 6 servidores.
**Debe aparecer:** 9 filas, una por departamento.

### Paso 12 — Optimización: solo se consulta el nodo necesario
```sql
-- Ver el plan de la consulta y el SQL que se envía al nodo remoto (push-down)
EXPLAIN (VERBOSE, COSTS OFF)
SELECT id_venta, total_bs FROM ventas_nacionales
WHERE departamento_id = 'SC' AND total_bs > 3500;
```
**Qué hace:** no ejecuta la consulta; muestra **cómo** la resolvería PostgreSQL.
**Debe aparecer:** solo `Foreign Scan on nodo2.ventas` (descarta los otros 5 nodos) y una línea `Remote SQL: ... WHERE ...`, que muestra que el filtro se hace **dentro** de Santa Cruz y solo viajan los resultados.

### Paso 13 — Unir datos de dos nodos (JOIN distribuido)
```sql
-- JOIN distribuido: ventas de Tarija + crédito que está en La Paz
SELECT * FROM ventas_tarija_con_credito WHERE estado_credito <> 'ACTIVO' LIMIT 5;
```
**Qué hace:** une ventas de **Tarija** con datos de crédito de **La Paz** y muestra clientes con crédito suspendido o bloqueado.
**Debe aparecer:** ventas con `id_venta` que empieza en 4 (Tarija) junto a su `estado_credito`.

### Paso 14 — Salir de la consola
```sql
-- Salir de la consola SQL y volver a PowerShell
\q
```
**Qué hace:** cierra la consola y vuelve a PowerShell.

---

## PARTE E — CAÍDA DE UN NODO Y AUTONOMÍA LOCAL

### Paso 15 — Cortar la red de Beni
```powershell
# Simular que se corta el internet de Beni (sigue encendido, pero aislado)
.\demo.ps1 cortar beni
```
**Qué hace:** desconecta Beni de la red. Sigue **encendido**, pero aislado del resto del país, como si se cortara su internet.
**Debe aparecer:** `Red cortada: nodo6_beni esta aislado...`.

### Paso 16 — Ver el estado con Beni caído
```powershell
# Ver si los 6 nodos están en línea y cuántas ventas tiene cada uno
.\demo.ps1 estado
```
**Qué hace:** La Paz intenta contactar a los 6 nodos.
**Debe aparecer:** Beni **SIN CONEXION**; los otros 5 siguen **EN LINEA**.

### Paso 17 — Los demás siguen vendiendo
```powershell
# Registrar una venta local en Santa Cruz (usa solo datos de ese nodo)
.\demo.ps1 venta santacruz
```
**Qué hace:** registra una venta nueva en Santa Cruz: elige un cliente y un producto, descuenta el inventario y guarda la venta.
**Debe aparecer:** un `id_venta_nueva` y el contador de ventas subió en 1.

### Paso 18 — Beni también sigue vendiendo, aislado
```powershell
# Registrar una venta local en Beni (usa solo datos de ese nodo)
.\demo.ps1 venta beni
```
**Qué hace:** registra una venta en Beni, que no tiene red.
**Debe aparecer:** la venta se guarda igual. Beni tiene todo lo que necesita localmente (**autonomía local**).

### Paso 19 — Reporte nacional con un nodo caído
```powershell
# Contar ventas del país usando solo los nodos que responden (tolerante a fallos)
.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales_disponibles();"
```
**Qué hace:** cuenta las ventas del país usando solo los nodos que responden.
**Debe aparecer:** un aviso `Nodo 6 - Beni no disponible` y el total de los otros 5 nodos.

> ⚠️ **No reconectes Beni todavía**: el paso 20 lo necesita desconectado.

---

## PARTE F — CONSISTENCIA EVENTUAL

### Paso 20 — Cambiar un precio con Beni desconectado
```powershell
# Cambiar el precio del producto 10 a Bs 99.90 en La Paz y ver cómo llega a los demás nodos
.\demo.ps1 catalogo 10 99.90
```
**Qué hace:** cambia el precio del producto **10** a **Bs 99.90** en La Paz y luego revisa el precio en los 6 nodos, 3 veces.
**Debe aparecer:** 5 nodos en **verde** con 99.90; Beni en **amarillo** con el precio viejo (5.00), porque está aislado.

### Paso 21 — Reconectar Beni
```powershell
# Devolver Beni a la red
.\demo.ps1 reconectar beni
```
**Qué hace:** devuelve Beni a la red.
**Debe aparecer:** `Red restaurada`.

### Paso 22 — Beni se pone al día solo
Espera unos 10 segundos:
```powershell
# Ver el precio del producto 10 en Beni
.\demo.ps1 sql beni "SELECT id_producto, nombre, precio_unitario FROM productos_catalogo WHERE id_producto = 10;"
```
**Qué hace:** consulta el precio del producto 10 en Beni.
**Debe aparecer:** **99.90**. Beni recibió automáticamente el cambio que le faltaba. (Si todavía sale 5.00, espera y repite.)

### Paso 23 — Devolver el precio original
```powershell
# Cambiar el precio del producto 10 a Bs 5.00 en La Paz y ver cómo llega a los demás nodos
.\demo.ps1 catalogo 10 5.00
```
**Qué hace:** restaura el precio a Bs 5.00 en todo el país.

---

## PARTE G — TRANSACCIONES DISTRIBUIDAS (2PC)

### Paso 24 — Ver el stock antes del traspaso
```powershell
# Ver el stock del producto 10 en los 9 departamentos
.\demo.ps1 stock 10
```
**Qué hace:** muestra cuántas unidades del producto **10** hay en el almacén de cada departamento.
**Debe aparecer:** 9 filas. **Anota** los números de **SC** y **BE**.

### Paso 25 — Traspaso normal Santa Cruz → Beni
```powershell
# Traspaso 2PC: mover 5 unidades del producto 10 de Santa Cruz a Beni
.\demo.ps1 traspaso SC BE 10 5
```
**Qué hace:** mueve **5** unidades del producto **10** de **Santa Cruz** a **Beni** con Compromiso en Dos Fases.
(Orden de los datos: origen · destino · producto · cantidad.)
**Debe aparecer:**
- `FASE 1`: los dos nodos votan **SÍ** (se preparan).
- `FASE 2`: `COMMIT PREPARED` en los dos.
- `TRASPASO COMPLETADO`: SC bajó 5 y BE subió 5.

### Paso 26 — ⭐ Beni se cae a mitad del traspaso
```powershell
# Prueba automática: Beni se cae a mitad del traspaso -> ROLLBACK en Santa Cruz
.\demo.ps1 caida-traspaso
```
**Qué hace (automático):** empieza un traspaso de 25 unidades de Santa Cruz a Beni y, a mitad del proceso, **corta la red de Beni**. Al final reconecta Beni.
**Debe aparecer:**
- Santa Cruz vota **SÍ**.
- Beni **no responde** (`[X]`).
- `ROLLBACK PREPARED ejecutado en Nodo 2 - Santa Cruz`: el **rollback automático** que pide el enunciado.
- `TRASPASO ABORTADO`: el stock de Santa Cruz **no cambió** y la bitácora dice **ABORTADO**.

---

## PARTE H — CONCURRENCIA (necesitas 2 terminales)

### Paso 27 — Dos traspasos al mismo tiempo
**Terminal 1:**
```powershell
# Traspaso 2PC: mover 10 unidades del producto 30 de Santa Cruz a Beni (con pausa de 10 s)
.\demo.ps1 traspaso SC BE 30 10 10
```
**Qué hace:** mueve 10 unidades del producto 30 de SC a BE. El último `10` es una **pausa de 10 segundos** en la que la fila del inventario queda **bloqueada**.

**Terminal 2** (inmediatamente):
```powershell
# Traspaso 2PC: mover 10 unidades del producto 30 de Santa Cruz a Cochabamba
.\demo.ps1 traspaso SC CB 30 10
```
**Qué hace:** intenta sacar el **mismo producto** de Santa Cruz hacia Cochabamba.
**Debe aparecer:** la terminal 2 **espera** a que termine la 1 y luego continúa sola. Las dos terminan en `COMPLETADO`.

### Paso 28 — Comprobar que las cuentas cuadran
```powershell
# Ver el stock del producto 30 en los 9 departamentos
.\demo.ps1 stock 30
```
**Qué hace:** muestra el stock final del producto 30.
**Debe aparecer:** SC bajó **20** (10 + 10), BE subió 10 y CB subió 10.

---

## PARTE I — OPCIONALES (si sobra tiempo o lo piden)

### Paso 29 — Recuperación de una transacción "en duda" (2 terminales)
**Terminal 1:**
```powershell
# Traspaso 2PC con pausa ENTRE la fase 1 y la fase 2 (para probar la recuperación)
docker compose run --rm coordinador traspaso --origen SC --destino BE --producto 20 --cantidad 7 --pausa-commit 15
```
**Qué hace:** inicia un traspaso que se detiene 15 segundos **después** de que los dos nodos votaron SÍ.

**Terminal 2**, cuando aparezca `ambos nodos estan PREPARADOS`:
```powershell
# Simular que se corta el internet de Beni (sigue encendido, pero aislado)
.\demo.ps1 cortar beni
```
**Qué hace:** corta Beni justo antes de la confirmación final. Beni queda "en duda".

Luego:
```powershell
# Devolver Beni a la red
.\demo.ps1 reconectar beni
# Completar las transacciones 2PC que quedaron en duda tras una caída
.\demo.ps1 recuperar
```
**Qué hacen:** reconectan Beni y revisan las transacciones pendientes. Según la bitácora de La Paz, la completan.
**Debe aparecer:** `Nodo 6 - Beni: trp_... -> COMMIT PREPARED`.

### Paso 30 — Escalabilidad: cargar más datos
```powershell
# Cargar 100000 ventas nuevas en Santa Cruz (prueba de escalabilidad)
.\demo.ps1 mas-ventas santacruz 100000
```
**Qué hace:** genera 100.000 ventas nuevas en Santa Cruz.
**Debe aparecer:** se cargan en unos 11 segundos y La Paz ve un total nacional de **150.000**.

---

## AL TERMINAR

### Paso 31 — Apagar
```powershell
# Apagar los 6 nodos (los datos se conservan)
docker compose stop
```
**Qué hace:** apaga los 6 servidores. Los datos se conservan.

---

## Resumen: qué hace cada comando de `demo.ps1`

| Comando | Qué hace |
|---|---|
| `.\demo.ps1 iniciar` | Enciende y configura todo (la primera vez carga los datos) |
| `.\demo.ps1 estado` | Muestra si cada nodo está en línea y cuántas ventas tiene |
| `.\demo.ps1 psql <nodo>` | Abre la consola SQL de un nodo (se sale con `\q`) |
| `.\demo.ps1 sql <nodo> "<consulta>"` | Ejecuta una consulta SQL en un nodo |
| `.\demo.ps1 cortar <nodo>` | Desconecta el nodo de la red (simula una caída) |
| `.\demo.ps1 reconectar <nodo>` | Vuelve a conectar el nodo |
| `.\demo.ps1 venta <nodo>` | Registra una venta local en ese nodo |
| `.\demo.ps1 stock <producto>` | Muestra el stock del producto en los 9 departamentos |
| `.\demo.ps1 traspaso <origen> <destino> <producto> <cantidad> [pausa]` | Traspaso de inventario con 2PC |
| `.\demo.ps1 caida-traspaso` | Demostración automática: Beni se cae a mitad del traspaso |
| `.\demo.ps1 recuperar` | Completa las transacciones 2PC que quedaron pendientes |
| `.\demo.ps1 catalogo <producto> <precio>` | Cambia un precio en La Paz y muestra cómo llega a los demás |
| `.\demo.ps1 mas-ventas <nodo> <cantidad>` | Carga más ventas de prueba en un nodo |
| `.\demo.ps1 reiniciar` | Borra todo y lo crea de nuevo desde cero |

**Nodos:** `lapaz`, `santacruz`, `cochabamba`, `tarija`, `oruro`, `beni`
**Departamentos:** `LP` La Paz · `SC` Santa Cruz · `CB` Cochabamba · `TJ` Tarija · `CH` Chuquisaca · `OR` Oruro · `PO` Potosí · `BE` Beni · `PA` Pando
