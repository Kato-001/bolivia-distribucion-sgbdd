# Entender el proyecto (explicación para el grupo)

Este documento explica **con palabras simples** qué hicimos, cómo funciona y cómo se relaciona con la vida real. Léelo **antes** de las guías técnicas: si entiendes esto, los comandos y la defensa se vuelven mucho más fáciles.

> **No necesitas saber Docker ni programar para entender esto.** Usamos el ejemplo de un **banco con sucursales** porque funciona igual que nuestra empresa.

---

## Índice

1. [La idea en 1 minuto](#1-la-idea-en-1-minuto)
2. [¿Qué problema resuelve?](#2-qué-problema-resuelve)
3. [Las piezas: Docker, contenedor, PostgreSQL y nodo](#3-las-piezas-docker-contenedor-postgresql-y-nodo)
4. [El ejemplo del banco](#4-el-ejemplo-del-banco)
5. [Cómo está armado nuestro sistema](#5-cómo-está-armado-nuestro-sistema)
6. [Los 5 conceptos clave explicados con el banco](#6-los-5-conceptos-clave-explicados-con-el-banco)
7. [El recorrido de una venta](#7-el-recorrido-de-una-venta)
8. [El recorrido de un traspaso (2PC)](#8-el-recorrido-de-un-traspaso-2pc)
9. [La guía de pruebas: simulamos situaciones reales](#9-la-guía-de-pruebas-simulamos-situaciones-reales)
10. [¿Los datos se guardan o se pierden?](#10-los-datos-se-guardan-o-se-pierden)
11. [Laboratorio vs. vida real (producción)](#11-laboratorio-vs-vida-real-producción)
12. [Qué es y qué NO es nuestro proyecto](#12-qué-es-y-qué-no-es-nuestro-proyecto)
13. [Qué hace cada archivo](#13-qué-hace-cada-archivo)
14. [Errores comunes de entendimiento](#14-errores-comunes-de-entendimiento)
15. [Glosario](#15-glosario)
16. [Resumen para decir en la defensa](#16-resumen-para-decir-en-la-defensa)

---

## 1. La idea en 1 minuto

> **BoliviaDistribución** es una empresa que vende productos en los 9 departamentos de Bolivia. En vez de tener **un solo servidor** en La Paz con todos los datos, tiene **6 servidores**, uno por región. Cada uno guarda los datos de su zona. Así cada región trabaja rápido y sigue funcionando aunque se corte el internet con las demás.
>
> Como no tenemos 6 servidores reales en 6 ciudades, usamos **Docker** para **simular** esos 6 servidores dentro de una sola laptop.

Eso es todo el proyecto. El resto son los detalles de **cómo** se reparten los datos, **cómo** se consultan juntos y **cómo** se hacen operaciones seguras entre regiones.

---

## 2. ¿Qué problema resuelve?

### Antes: base de datos centralizada (un solo servidor)

```
   Beni ─────┐
   Tarija ───┤
   Oruro ────┼──── internet ────► [ SERVIDOR ÚNICO EN LA PAZ ]
   Cbba. ────┤                         (todos los datos)
   S. Cruz ──┘
```

| Problema | Qué pasa en la vida real |
|---|---|
| **Si se corta el internet** | La sucursal de Beni **no puede vender**: no puede ni ver el precio de un producto |
| **Lentitud (latencia)** | Cada venta viaja hasta La Paz y vuelve; con internet lento (Beni, Pando) todo se demora |
| **Un solo punto de falla** | Si el servidor de La Paz se cae, **todo el país** deja de funcionar |
| **Sobrecarga** | Santa Cruz vende muchísimo y satura el único servidor |

### Después: base de datos distribuida (nuestro proyecto)

```
 [Servidor S. Cruz]   [Servidor Cbba.]   [Servidor Tarija]   [Servidor Oruro]   [Servidor Beni]
         \                  |                   |                  |                 /
          \_________________|_______ red _______|__________________|________________/
                                          |
                                [Servidor La Paz (central)]
```

- Cada región guarda **sus propios datos** en **su propio servidor**.
- Si se corta el internet, **cada región sigue trabajando** con lo que tiene.
- La Paz puede ver **todo el país junto** cuando necesita reportes.

---

## 3. Las piezas: Docker, contenedor, PostgreSQL y nodo

Esta es la parte que más se confunde. **Docker NO es una base de datos.**

| Pieza | ¿Qué es? | Analogía |
|---|---|---|
| **Docker** | Un programa que crea "computadoras simuladas" dentro de tu computadora | El **edificio** con espacio para poner servidores |
| **Contenedor** | Una de esas computadoras simuladas. Tiene su propio disco, memoria y dirección de red | Un **servidor** dentro del edificio |
| **PostgreSQL** | El programa de **base de datos** (como MySQL o SQL Server) que corre dentro de cada contenedor | El **sistema** del banco que guarda las cuentas |
| **Nodo** | Contenedor + PostgreSQL + los datos de una región | Una **sucursal completa** con su servidor y sus datos |
| **Red Docker** (`bolivia_red`) | La red que conecta los contenedores entre sí | El **internet** que une las ciudades |
| **Volumen** | El "disco duro" donde cada contenedor guarda sus datos permanentemente | El **disco** del servidor |

```
TU LAPTOP
│
└── DOCKER  (simula la infraestructura de todo el país)
    │
    ├── Contenedor "nodo1_lapaz"       ← simula el servidor de La Paz
    │      └── PostgreSQL → datos de La Paz + datos financieros + catálogo maestro
    │
    ├── Contenedor "nodo2_santacruz"   ← simula el servidor de Santa Cruz
    │      └── PostgreSQL → datos de Santa Cruz + copia del catálogo
    │
    ├── Contenedor "nodo3_cochabamba"  ← simula el servidor de Cochabamba
    ├── Contenedor "nodo4_tarija"      ← simula el servidor de Tarija (+ Chuquisaca)
    ├── Contenedor "nodo5_oruro"       ← simula el servidor de Oruro (+ Potosí)
    └── Contenedor "nodo6_beni"        ← simula el servidor de Beni (+ Pando)
    │
    └── Red "bolivia_red"  ← simula el internet entre las ciudades
```

### ¿Por qué Docker y no instalar PostgreSQL 6 veces?

- No se puede instalar PostgreSQL 6 veces en la misma PC de forma limpia: chocarían entre ellos.
- Docker **aísla** a cada uno: cada contenedor cree que es una computadora distinta.
- Con un solo archivo (`docker-compose.yml`) y un solo comando, se crean los 6 servidores **iguales** en cualquier PC. Por eso todos los del grupo pueden tener el mismo sistema.
- Podemos **simular fallas reales**, como cortar la red de un servidor, sin romper nada.

### ¿Un contenedor es una máquina virtual?

No exactamente. Una máquina virtual simula una computadora completa con su propio Windows o Linux, y es pesada. Un contenedor es mucho **más liviano**: comparte el "motor" de la computadora pero tiene sus propios archivos, red y procesos. Por eso los 6 nodos arrancan en segundos y la laptop lo aguanta.

---

## 4. El ejemplo del banco

Imagina el **Banco Nacional** con sucursales en todo el país. Funciona exactamente como nuestro proyecto:

| En el banco | En nuestro proyecto |
|---|---|
| Cada sucursal tiene **su servidor** con las cuentas de sus clientes | Cada **nodo** tiene las **ventas y clientes** de su región |
| Un depósito en Santa Cruz se guarda **en el servidor de Santa Cruz** | Una venta en Santa Cruz se guarda **en el nodo de Santa Cruz** |
| Las **tasas de interés** son iguales en todo el país; cada sucursal tiene una copia y solo la oficina central las cambia | El **catálogo de productos y precios** está copiado en los 6 nodos y solo La Paz lo cambia |
| El **historial crediticio** solo lo guarda la oficina central, por seguridad | Los **datos financieros** de los clientes solo están en La Paz |
| Si se cae el internet de una sucursal, **sigue atendiendo** | Si se cae la red de Beni, **Beni sigue vendiendo** |
| Una **transferencia** entre cuentas de dos ciudades se hace completa o no se hace | Un **traspaso de mercadería** entre dos almacenes se hace completo o no se hace (2PC) |
| El **gerente general** ve el reporte de todas las sucursales juntas | **La Paz** ve las ventas de todo el país con una sola consulta |

> La diferencia es que nosotros no movemos **dinero**, movemos **ventas y mercadería**. La lógica es la misma.

---

## 5. Cómo está armado nuestro sistema

| Nodo | Simula el servidor de | Departamentos que atiende | Qué guarda |
|---|---|---|---|
| **1 – La Paz** | La oficina **central** | LP | Ventas de La Paz, **datos financieros de todos los clientes**, catálogo **maestro**, vistas del país, bitácora de traspasos |
| **2 – Santa Cruz** | Centro de mayor venta | SC | Ventas, clientes e inventario de Santa Cruz + copia del catálogo |
| **3 – Cochabamba** | Centro de distribución | CB | Ventas, clientes e inventario de Cochabamba + copia del catálogo |
| **4 – Tarija** | Sub-nodo Sur | TJ y CH | Ventas, clientes e inventario de Tarija y Chuquisaca + copia del catálogo |
| **5 – Oruro** | Sub-nodo Occidente | OR y PO | Ventas, clientes e inventario de Oruro y Potosí + copia del catálogo |
| **6 – Beni** | Sub-nodo Amazonía | BE y PA | Ventas, clientes e inventario de Beni y Pando + copia del catálogo |

**¿Por qué hay nodos que atienden 2 departamentos?** Porque lo dice el enunciado: los departamentos con menos ventas comparten servidor para ahorrar costos. Es como un banco que tiene una sola oficina regional para dos ciudades pequeñas.

**Datos de prueba:** cargamos **50.000 ventas** (con unas 100.000 líneas de detalle), 3.600 clientes, 200 productos y el inventario de 9 almacenes. Las ventas están repartidas según el tamaño de cada región: Santa Cruz tiene 15.000 y Beni 3.000.

---

## 6. Los 5 conceptos clave explicados con el banco

### 6.1 Fragmentación horizontal: dividir por **filas**

> "Cada sucursal guarda **sus** cuentas."

La tabla de VENTAS es **una sola tabla lógica**, pero sus **filas** están repartidas: las filas de Santa Cruz en el nodo de Santa Cruz, las de Beni en el de Beni, etc.

```
TABLA VENTAS (lógica, de todo el país)
┌────────┬──────┬───────┐
│ id     │ depto│ total │
├────────┼──────┼───────┤
│ ...    │ LP   │  ...  │  ──► se guarda en el nodo La Paz
│ ...    │ SC   │  ...  │  ──► se guarda en el nodo Santa Cruz
│ ...    │ BE   │  ...  │  ──► se guarda en el nodo Beni
└────────┴──────┴───────┘
```

**Regla de seguridad:** cada nodo tiene una regla (`CHECK`) que **no deja** guardar una venta de otro departamento. Si intentas guardar una venta de La Paz en Santa Cruz, da error. Así nunca se mezclan los datos.

### 6.2 Fragmentación vertical: dividir por **columnas**

> "Los datos del cliente que ve el cajero están en la sucursal; el historial crediticio solo en la central."

La tabla CLIENTES se partió **por columnas**:

```
CLIENTE COMPLETO:  id | nit | nombre | teléfono | dirección | límite de crédito | saldo | riesgo
                   └──────── datos públicos ────────────────┘ └───── datos financieros ──────┘
                        guardados en CADA nodo                    guardados SOLO en La Paz
```

El `id` del cliente está en las dos partes; con él se pueden **volver a unir** cuando hace falta (vista `clientes_completos`).

**¿Por qué?** Por **seguridad y auditoría**: si alguien entra al servidor de Beni, no encuentra los datos de crédito, porque esa tabla **ni siquiera existe** en Beni.

### 6.3 Replicación: **copias** de una tabla

> "Las tasas de interés son iguales en todo el país, así que cada sucursal tiene una copia."

El **catálogo de productos** (nombres y precios) está **copiado entero en los 6 nodos**. Así, al vender, cada nodo consulta el precio **en su propia copia**, sin preguntarle a nadie por internet.

- Solo **La Paz** puede cambiar precios (es la **copia primaria** o maestra).
- Cuando La Paz cambia un precio, el cambio **viaja solo** a los demás nodos en menos de un segundo.
- Si un nodo está desconectado, recibe el cambio **cuando vuelve**. A esto se le llama **consistencia eventual**: "tarde o temprano todos tienen lo mismo".
- Si alguien intenta cambiar el precio en Beni, el sistema **no lo deja**: es una copia de solo lectura.

**Diferencia clave:** la **fragmentación DIVIDE** los datos (cada parte en un lugar distinto); la **replicación COPIA** los datos (la misma información en varios lugares).

### 6.4 Transparencia: ver todo como si fuera **una sola base**

> "El gerente pide el reporte nacional y no le importa en qué sucursal está cada cuenta."

Desde La Paz, un analista escribe:

```sql
-- Ver TODAS las ventas del país como si fuera una sola tabla (transparencia)
SELECT * FROM ventas_nacionales;
```

y recibe las **50.000 ventas de todo el país**, sin saber que vienen de 6 servidores distintos. Eso se logra con:

- **postgres_fdw**: una extensión que permite a La Paz "ver" las tablas de los otros servidores como si fueran suyas.
- **Vistas**: consultas guardadas con nombre que juntan las 6 partes.

Además, el sistema es **inteligente**: si pides solo las ventas de Santa Cruz, **solo le pregunta a Santa Cruz** y no molesta a los otros 5. Es la **optimización** que vimos en clase (eliminación de fragmentos y *push-down*).

### 6.5 Transacción distribuida (2PC): **todo o nada** entre dos servidores

> "Una transferencia entre dos ciudades: no puede salir el dinero de una cuenta sin llegar a la otra."

Cuando se mueve mercadería de Santa Cruz a Beni, hay que modificar **dos servidores**: restar en Santa Cruz y sumar en Beni. Si solo se hace una parte, se pierde o se duplica mercadería.

El **Compromiso en Dos Fases (2PC)** lo evita, como un **matrimonio**:

1. **Fase 1, "¿aceptas?":** el coordinador pregunta a cada servidor si está listo. Cada uno guarda su parte en el disco y responde **"SÍ, acepto"**.
2. **Fase 2, "los declaro…":** solo si **los dos** dijeron SÍ, el coordinador ordena **confirmar** en ambos. Si **uno** no responde o dice NO, ordena **deshacer** en ambos.

> Si Beni pierde la conexión a mitad del traspaso, Santa Cruz **deshace automáticamente** su parte. Es la prueba más importante del proyecto.

---

## 7. El recorrido de una venta

Así viaja una venta por el sistema, paso a paso:

```
1. Un cliente compra 2 cajas de agua en la tienda de Riberalta (Beni).
2. El sistema de la tienda llama a registrar_venta() en el NODO BENI.
3. Beni busca el cliente  ──► en SU tabla de clientes      (local, sin internet)
4. Beni busca el precio   ──► en SU copia del catálogo     (local, sin internet)
5. Beni revisa el stock   ──► en SU inventario             (local, sin internet)
6. Beni descuenta el stock y guarda la venta y su detalle  (local)
7. ✔ Venta lista. Nunca hizo falta hablar con La Paz.

Más tarde, en La Paz:
8. Un analista ejecuta SELECT * FROM ventas_nacionales
9. La Paz le pide los datos a Beni por la red (postgres_fdw) y los junta con los demás.
10. La venta de Riberalta aparece en el reporte nacional.
```

**Lo importante:** la venta **no depende** de La Paz ni de internet. Por eso Beni puede seguir vendiendo aunque esté aislado. Eso es la **autonomía local**.

---

## 8. El recorrido de un traspaso (2PC)

Santa Cruz envía 5 unidades del producto 10 a Beni:

```
COORDINADOR                SANTA CRUZ                    BENI
    │                          │                           │
    │── "resta 5 del stock" ──►│ (bloquea la fila,         │
    │                          │  aún no confirma)         │
    │── "suma 5 al stock" ─────────────────────────────────►│ (aún no confirma)
    │                          │                           │
    │═══ FASE 1: ¿listos? ════►│ guarda en disco → "SÍ"    │
    │═══ FASE 1: ¿listos? ═════════════════════════════════►│ guarda en disco → "SÍ"
    │                          │                           │
    │ anota "CONFIRMAR" en la bitácora de La Paz           │
    │                          │                           │
    │═══ FASE 2: confirmar ═══►│ ✔ hecho                   │
    │═══ FASE 2: confirmar ════════════════════════════════►│ ✔ hecho
```

### ¿Y si algo falla?

| Qué falla | Qué hace el sistema | Resultado |
|---|---|---|
| Beni no responde antes de empezar | No se toca nada | Nadie cambió |
| Beni se cae **durante la Fase 1** | **Deshace** lo de Santa Cruz (`ROLLBACK PREPARED`) | Nadie cambió ✔ |
| Beni se cae **después de decir SÍ** | Santa Cruz confirma; Beni queda "en espera" con su parte guardada. Cuando vuelve, el comando `recuperar` revisa la bitácora y lo termina | Los dos cambian ✔ |
| Santa Cruz no tiene stock suficiente | Cancela antes de empezar | Nadie cambió ✔ |
| Dos traspasos sacan lo mismo a la vez | El segundo **espera** a que termine el primero | Las cuentas cuadran ✔ |

**En ningún caso** se pierde o se duplica mercadería. Eso es lo que significa **ACID** (atomicidad, consistencia, aislamiento y durabilidad).

---

## 9. La guía de pruebas: simulamos situaciones reales

Los comandos de la guía **no son el uso diario** del sistema. Son **simulaciones** de cosas que pasarían en la vida real, para **demostrarle al ingeniero** que el diseño funciona.

| Comando | Situación real que simula |
|---|---|
| `docker compose start` | Encender los servidores de todas las sucursales por la mañana |
| `.\demo.ps1 estado` | El gerente en La Paz revisa si todas las sucursales están conectadas |
| `.\demo.ps1 venta beni` | Un **cajero** en Beni registra una venta |
| `.\demo.ps1 sql santacruz "INSERT ... 'LP' ..."` | Alguien intenta guardar un dato en la **sucursal equivocada** (el sistema lo impide) |
| `.\demo.ps1 sql beni "SELECT * FROM clientes_financiero;"` | Alguien en Beni intenta ver **datos de crédito** (no existen ahí) |
| `.\demo.ps1 sql beni "UPDATE productos_catalogo ..."` | Alguien en Beni intenta **cambiar un precio** por su cuenta (no lo deja) |
| `SELECT * FROM ventas_nacionales` | Un **analista** saca el reporte de ventas de todo el país |
| `.\demo.ps1 cortar beni` | **Se corta el internet** de la sucursal de Beni (lluvias, falla del proveedor…) |
| `.\demo.ps1 reconectar beni` | Vuelve el internet |
| `.\demo.ps1 catalogo 10 99.90` | La **oficina central cambia un precio** y llega a todas las sucursales |
| `.\demo.ps1 traspaso SC BE 10 5` | Un **camión lleva mercadería** del almacén de Santa Cruz al de Beni |
| `.\demo.ps1 caida-traspaso` | Se corta el internet de Beni **justo durante** ese traspaso |
| `.\demo.ps1 recuperar` | El técnico de sistemas **resuelve** operaciones que quedaron a medias tras una caída |
| `.\demo.ps1 mas-ventas santacruz 100000` | Llega la **temporada alta** y Santa Cruz vende muchísimo más |
| `.\demo.ps1 reiniciar` | ⚠️ **No existe en la vida real.** Solo sirve en el laboratorio para empezar de cero |

---

## 10. ¿Los datos se guardan o se pierden?

**Se guardan**, igual que en un sistema real. Una venta, un traspaso o un cambio de precio **queda guardado**.

¿Dónde? Cada nodo guarda sus datos en un **volumen** de Docker (su "disco duro"). Aunque apagues los contenedores o la laptop, el disco conserva todo.

| Acción | ¿Se pierden los datos? | Explicación |
|---|---|---|
| Apagar la laptop | ❌ No | Los volúmenes quedan en el disco |
| `docker compose stop` → `docker compose start` | ❌ No | Es como apagar y prender los servidores |
| Cerrar Docker Desktop | ❌ No | Igual que lo anterior |
| `.\demo.ps1 cortar beni` | ❌ No | Beni queda aislado pero conserva todo |
| `.\demo.ps1 venta`, `traspaso`, `catalogo` | ❌ No, **se agregan o modifican** datos | Son operaciones normales del negocio |
| `.\demo.ps1 reiniciar` / `docker compose down -v` | ✅ **Sí, borra todo** | Destruye los volúmenes y vuelve a cargar los 50.000 datos de prueba |

> **Consejo:** antes de la presentación ejecuta `.\demo.ps1 reiniciar` para empezar con exactamente 50.000 ventas. Durante la presentación **no** lo uses.

---

## 11. Laboratorio vs. vida real (producción)

"Producción" significa el sistema **funcionando de verdad**, con usuarios reales. Nuestro proyecto es un **prototipo de laboratorio**. Así se vería cada parte en la vida real:

| En nuestro laboratorio | En la vida real (producción) |
|---|---|
| 6 contenedores Docker en **una laptop** | 6 **servidores físicos o en la nube**, uno en cada ciudad |
| La red `bolivia_red` de Docker | **Internet / VPN / fibra** entre las ciudades |
| `.\demo.ps1 cortar beni` | Un corte de internet **real** en Beni |
| Datos de prueba generados (50.000 ventas inventadas) | Ventas **reales** de clientes reales |
| Nosotros escribimos SQL en la terminal | Los cajeros usan un **programa con botones** (punto de venta, app web) que por dentro llama a nuestras funciones |
| `.\demo.ps1 traspaso SC BE 10 5` | El encargado de almacén presiona **"Enviar mercadería"** en su sistema |
| Contraseña `bolivia123` en un archivo | Contraseñas seguras, conexiones **cifradas** (SSL), copias de seguridad diarias |
| `.\demo.ps1 reiniciar` | **Nunca** se borra todo: se perderían datos reales |

**Lo importante:** el **diseño** es el mismo. Para pasar a producción no hay que rehacer nada: solo cambiar las direcciones de los servidores (en vez de `nodo6_beni` sería la IP del servidor de Beni) y reforzar la seguridad.

---

## 12. Qué es y qué NO es nuestro proyecto

### ✅ SÍ es

- La **capa de base de datos** (el "backend de datos") de una empresa distribuida.
- El **motor** que decide **dónde** se guarda cada dato, **cómo** se copia, **cómo** se consulta todo junto y **cómo** se hacen operaciones seguras entre ciudades.
- Un **prototipo funcional** que se puede probar y demostrar.

### ❌ NO es

- **Una aplicación con pantallas** para los cajeros. No hicimos una página web ni una app.
- **Un sistema en producción** con usuarios reales.
- **Docker como base de datos:** Docker solo simula los servidores; la base de datos es PostgreSQL.

> **¿Está bien que no tenga pantallas?** Sí. La materia es **Bases de Datos Distribuidas** y el enunciado pide distribución de datos, fragmentación, replicación, transparencia y transacciones. Una interfaz gráfica no suma a la rúbrica. Si el ingeniero pregunta: *"Nuestro proyecto es la capa de datos; una aplicación de punto de venta llamaría a funciones como `registrar_venta()` o al coordinador de traspasos."*

---

## 13. Qué hace cada archivo

Para que sepas qué abrir si te preguntan "¿dónde está…?":

| Archivo | Qué contiene (en simple) |
|---|---|
| `docker-compose.yml` | La "receta" que le dice a Docker que cree los 6 servidores, cómo se llaman, qué departamentos atiende cada uno y cómo se conectan |
| `demo.ps1` | Nuestro "control remoto": convierte comandos largos de Docker en comandos cortos (`estado`, `cortar`, `traspaso`…) |
| `scripts/00_init_nodo.sh` | Lo primero que ejecuta cada servidor al nacer: crea sus tablas según su departamento |
| `scripts/01_esquema_local.sql` | Las **tablas** de cada nodo, las reglas `CHECK` de fragmentación, el bloqueo del catálogo y la función `registrar_venta()` |
| `scripts/02_nodo_central.sql` | Lo que **solo tiene La Paz**: catálogo maestro, datos financieros y bitácora de traspasos |
| `scripts/03_datos_prueba.sql` | Genera los **datos de prueba** (las 50.000 ventas) |
| `scripts/04_fdw_vistas.sql` | Conecta La Paz con los demás y crea las **vistas** como `ventas_nacionales` |
| `scripts/05_clientes_financiero.sql` | Carga los datos financieros de los clientes en La Paz |
| `scripts/06_mas_ventas.sql` | Agrega más ventas para probar que el sistema **escala** |
| `scripts/configurar.sh` | Se ejecuta **una vez** al inicio: conecta la replicación, carga los datos y crea las vistas |
| `coordinador/coordinador_2pc.py` | El **coordinador de traspasos**: el programa que hace el 2PC |
| `docs/` | Toda la documentación (este archivo, la guía, las preguntas, la arquitectura) |

---

## 14. Errores comunes de entendimiento

| ❌ Idea equivocada | ✅ Lo correcto |
|---|---|
| "Docker es la base de datos" | Docker **simula los servidores**. La base de datos es **PostgreSQL**, que corre dentro de cada contenedor |
| "Los 6 nodos son la misma base de datos copiada 6 veces" | **No.** Cada nodo tiene **datos distintos** (los de su región). Solo el **catálogo** está copiado en todos |
| "Cortar Beni es apagarlo" | No: Beni **sigue encendido**, solo queda **sin red**. Por eso puede seguir vendiendo |
| "Si apago la laptop pierdo todo" | No. Los datos están en los volúmenes. Solo `reiniciar` borra |
| "La guía de pruebas es cómo se usa el sistema" | La guía **simula situaciones reales** para demostrar que el diseño funciona |
| "Fragmentar y replicar es lo mismo" | **Fragmentar DIVIDE** (cada parte en un lugar); **replicar COPIA** (lo mismo en varios lugares) |
| "Los errores en las pruebas significan que algo está mal" | Varios errores son **esperados**: demuestran que el sistema **protege** los datos (por ejemplo, el `CHECK` que impide guardar en el nodo equivocado) |
| "El 2PC es un script que simula" | Es real: usa el 2PC **nativo de PostgreSQL** (`PREPARE TRANSACTION`). Python solo hace de **coordinador** |
| "Como todo está en una laptop, no es distribuido" | Sí lo es: los 6 servidores **no comparten disco ni memoria** y solo se comunican **por la red**, como servidores en ciudades distintas |

---

## 15. Glosario

| Término | Significado simple |
|---|---|
| **BDD** | Base de Datos Distribuida: datos repartidos en varios servidores que funcionan como uno solo |
| **SGBDD** | El software que administra una BDD y oculta la distribución al usuario |
| **Nodo** | Cada servidor del sistema (en nuestro caso, cada contenedor con PostgreSQL) |
| **Contenedor** | Computadora simulada por Docker |
| **Volumen** | Disco donde un contenedor guarda sus datos de forma permanente |
| **Fragmento** | Un pedazo de una tabla guardado en un nodo |
| **Fragmentación horizontal** | Dividir una tabla por **filas** (ventas por departamento) |
| **Fragmentación vertical** | Dividir una tabla por **columnas** (datos públicos / financieros) |
| **Fragmentación mixta** | Combinar las dos |
| **Fragmentación derivada** | Una tabla se reparte siguiendo a otra (el detalle va donde va su venta) |
| **Réplica** | Una copia de una tabla en otro nodo |
| **Copia primaria** | La única copia que se puede modificar (el catálogo de La Paz) |
| **Replicación asíncrona** | La copia se actualiza un instante después, no al mismo tiempo |
| **Consistencia eventual** | "Tarde o temprano todas las copias quedan iguales" |
| **Transparencia** | El usuario consulta sin saber dónde están los datos |
| **postgres_fdw** | Extensión que permite a un PostgreSQL leer tablas de otro PostgreSQL |
| **Vista** | Una consulta guardada con nombre (por ejemplo, `ventas_nacionales`) |
| **Autonomía local** | Cada nodo puede trabajar solo, sin depender de los demás |
| **Transacción** | Un grupo de operaciones que se hace completo o no se hace |
| **2PC** | Compromiso en Dos Fases: protocolo para que una transacción en varios servidores sea "todo o nada" |
| **Coordinador** | El programa que dirige el 2PC (pregunta, decide y ordena) |
| **Rollback** | Deshacer los cambios de una transacción |
| **Commit** | Confirmar definitivamente los cambios |
| **ACID** | Atomicidad, Consistencia, Aislamiento y Durabilidad: garantías de una transacción correcta |
| **Bitácora** | Registro de decisiones del coordinador, guardado en La Paz |
| **Producción** | El sistema funcionando de verdad con usuarios reales |

---

## 16. Resumen para decir en la defensa

> "Nuestro proyecto es una **base de datos distribuida** para una empresa con presencia en los 9 departamentos. En vez de un solo servidor central, usamos **6 nodos PostgreSQL**, uno por región, que simulamos con **Docker** porque no tenemos 6 servidores físicos.
>
> Las **ventas** están **fragmentadas horizontalmente**: cada región guarda las suyas. Los **clientes** están **fragmentados verticalmente**: los datos públicos en cada región y los **financieros solo en La Paz**, por seguridad. El **catálogo** está **replicado** en todos los nodos para que cada venta sea local.
>
> Desde La Paz, con **postgres_fdw** y **vistas**, se consulta todo el país como si fuera una sola base: eso es la **transparencia**. Los **traspasos** de mercadería entre regiones usan **Compromiso en Dos Fases**, así que si un nodo se cae a mitad, el otro hace **rollback automático** y no se pierde nada.
>
> Lo demostramos simulando situaciones reales: cortes de internet, ventas con un nodo aislado, cambios de precio y traspasos que fallan a mitad."

---

### ¿Y ahora qué leo?

| Si quieres… | Lee |
|---|---|
| Instalar el proyecto en tu PC | [INSTALACION.md](INSTALACION.md) |
| Ensayar la presentación | [PASO_A_PASO.md](PASO_A_PASO.md) |
| Entender cada comando a fondo | [GUIA_PRUEBAS.md](GUIA_PRUEBAS.md) |
| Prepararte para las preguntas | [PREGUNTAS_DEFENSA.md](PREGUNTAS_DEFENSA.md) |
| Ver el diseño técnico completo | [arquitectura.md](arquitectura.md) |
