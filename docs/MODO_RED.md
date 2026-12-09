# Modo red: cada nodo en una computadora distinta

En el modo normal los 6 nodos corren en **una sola PC**. En el **modo red**, cada integrante corre **su nodo en su propia laptop**, y todas se conectan por una **VPN** (o por la misma WiFi). Es como en la vida real: el servidor de La Paz en La Paz, el de Beni en Beni, conectados por internet.

```
   Laptop 1 (La Paz)          Laptop 2 (Santa Cruz)        Laptop 6 (Beni)
  ┌──────────────────┐       ┌──────────────────┐        ┌──────────────────┐
  │ nodo1_lapaz      │       │ nodo2_santacruz  │  ...   │ nodo6_beni       │
  │ 100.101.1.1:5431 │       │ 100.101.1.2:5432 │        │ 100.101.1.6:5436 │
  └────────┬─────────┘       └────────┬─────────┘        └────────┬─────────┘
           └──────────────── VPN (Tailscale / Radmin) ────────────┘
                 Laptop del coordinador y del monitor (sin nodo)
```

**Lo que se ve en la presentación:**
- `.\demo.ps1 monitor` en **cada** laptop: un panel en vivo con los 6 nodos (EN LÍNEA / CAÍDO), sus ventas, el precio del catálogo en cada copia y el estado de la replicación.
- Cuando La Paz cambia un precio, **todas las pantallas** muestran el nuevo precio en unos segundos.
- Cuando el compañero de Beni **desconecta su VPN** (una caída de red real), **todos los monitores** lo marcan CAÍDO. Beni sigue vendiendo en su laptop (autonomía local), y al volver recibe los cambios que se perdió.

> El modo de una sola PC sigue funcionando igual. El modo red solo se activa si existe el archivo `red.env`.

---

## Resumen en pasos sencillos (con Tailscale)

**En las 6 laptops que tienen nodo** (Sergio, Ana Carolina, Daniel, Annett, Brayan y Roberto):

1. Tener **Docker Desktop** abierto y el proyecto actualizado (`git pull`). Si es la primera vez: [INSTALACION.md](INSTALACION.md).
2. Instalar **Tailscale** (<https://tailscale.com/download>) e iniciar sesión con la **cuenta del grupo**. El ícono de Tailscale debe decir *Connected*.
3. Abrir PowerShell **como administrador**, entrar a la carpeta del proyecto y ejecutar `.\demo.ps1 red-firewall` (una sola vez).
4. Ejecutar `.\demo.ps1 red-ip` y mandar al grupo la IP que empieza con **100.**

**Sergio (central):**

5. Arma `red.env` con las 6 IP (paso 4 de abajo) y lo pasa por WhatsApp. Cada uno lo guarda en la carpeta del proyecto con el nombre `red.env`.
6. Enciende La Paz y la página: `.\demo.ps1 red-nodo lapaz` (usuario `sergio`) y luego `.\demo.ps1 panel`.
   En la página, las demás aparecen en **rojo: PC NO CONECTADA** (aún no están en la VPN) o en **ámbar: BD APAGADA** (la laptop ya está conectada, pero su nodo no se encendió).

**Cada compañero:**

7. Enciende su nodo con su usuario, por ejemplo Roberto: `.\demo.ps1 red-nodo beni`.
   En la página de Sergio, Beni pasa a **verde: ACTIVA** (computadora conectada + base de datos encendida).

**Cuando las 6 estén en verde (solo Sergio, una vez):**

8. `.\demo.ps1 red-configurar` → suscripciones, 50.000 ventas y vistas distribuidas. Debe terminar con **SISTEMA DISTRIBUIDO LISTO**.

**Probar:**

9. Cada uno modifica **su** base de datos desde VS Code (SQLTools, conexión de su nodo en `localhost`) o desde PowerShell (`.\demo.ps1 venta beni`). En la página de Sergio se ve al instante: pico en la gráfica, *Modificaciones detectadas*, *Últimas ventas* y los registros de su tarjeta. En PowerShell, `.\demo.ps1 monitor` muestra lo mismo en modo texto.

| Lo que dice la página | Qué significa | Qué hacer |
|---|---|---|
| Verde **ACTIVA** | Computadora conectada y base de datos encendida | Nada |
| Ámbar **BD APAGADA** | La laptop está en la VPN, pero su nodo no está encendido | Que ejecute `.\demo.ps1 red-nodo <su nodo>` |
| Rojo **PC NO CONECTADA** | No se llega a esa laptop | Revisar que Tailscale diga *Connected*, que Docker Desktop esté abierto y que haya hecho el paso 3 |

---

## Requisitos

- En cada laptop: **Docker Desktop** abierto y el proyecto actualizado (`git pull`).
- Todas conectadas a la misma VPN o a la misma red WiFi.
- Unos 30 minutos la primera vez.

## Reparto de los nodos

La laptop de **Sergio es la central**: corre La Paz (nodo central, registro de trabajadores, bitácora 2PC) y la **página web de monitoreo**, que se proyecta en la presentación. Cada compañero corre **su** nodo en **su** laptop.

| Laptop | Integrante | Nodo que corre | Usuario | Comando para encender |
|---|---|---|---|---|
| 1 (**central**) | Sergio | La Paz + página web | `sergio` (ADMIN) | `.\demo.ps1 red-nodo lapaz` y luego `.\demo.ps1 panel` |
| 2 | Ana Carolina | Santa Cruz | `ana` | `.\demo.ps1 red-nodo santacruz` |
| 3 | Daniel | Cochabamba | `daniel` | `.\demo.ps1 red-nodo cochabamba` |
| 4 | Annett | Tarija y Chuquisaca | `annett` | `.\demo.ps1 red-nodo tarija` |
| 5 | Brayan | Oruro y Potosí | `brayan` | `.\demo.ps1 red-nodo oruro` |
| 6 | Roberto | Beni y Pando | `roberto` | `.\demo.ps1 red-nodo beni` |
| 7 | Angelica | Operadora de La Paz **desde su laptop** (cambia precios del catálogo) | `angelica` | — (sin nodo) |
| 8 | Carlos | Coordinador 2PC (traspasos) | `carlos` | — (sin nodo) |
| 9 | Luis Miguel | Analista: consultas y auditoría | `luis` | — (sin nodo) |

Todos tienen la clave inicial `bolivia2026`. Para que cada uno **solo pueda entrar desde su laptop**, Sergio fija la IP de cada compañero en la página web (*Registro de trabajadores* → *Editar* → *IP permitida*), con la IP de la VPN que dio `.\demo.ps1 red-ip`.

### Qué ve la página de la central

- El **mapa** y las 6 tarjetas con el **responsable** y dos estados separados: **Computadora** (CONECTADA / NO CONECTADA, con su IP) y **Base de datos** (ENCENDIDA / APAGADA).
- **Actividad en vivo de las bases de datos:** cada venta, cambio de inventario, traspaso o cambio de precio que haga cualquier compañero en su nodo aparece en unos segundos (por ejemplo `Nodo 6 - Beni: ventas +1 nuevas | inventario 1 modificadas`).
- **Últimas ventas del país:** las ventas más recientes de los 6 nodos juntas, con las nuevas resaltadas en verde.
- **Conexiones:** quién está conectado a cada nodo, incluido pgAdmin o DBeaver.

### Trabajar con pgAdmin o DBeaver (opcional)

Cada compañero puede abrir **su** base de datos con pgAdmin o DBeaver, como en una empresa, y lo que modifique aparece en la página de la central:

| Dato | Valor |
|---|---|
| Host | `localhost` (su propio nodo) o la IP de la VPN de otra laptop |
| Puerto | `5430 + número de nodo` (La Paz 5431, Santa Cruz 5432, ..., Beni 5436) |
| Base de datos | `bolivia` |
| Usuario / clave | `postgres` / `bolivia123` |

> Tiene que ser **PostgreSQL** (el que viene dentro de Docker). MariaDB o MySQL no sirven: el proyecto usa funciones propias de PostgreSQL (replicación lógica, postgres_fdw y PREPARE TRANSACTION para el 2PC). pgAdmin y DBeaver son solo **programas para ver** la base de datos; el servidor sigue siendo el contenedor de Docker.

Ejemplo para la presentación: Roberto registra una venta en Beni desde DBeaver (`SELECT registrar_venta(<id_cliente>, 10, 2);`) y en el proyector aparece al instante en *Actividad en vivo* y en *Últimas ventas*.

Si hay menos laptops, una puede correr **varios nodos**: `.\demo.ps1 red-nodo tarija oruro`. En `red.env`, esos nodos llevan la misma IP.

---

## Paso 1 — Conectar las laptops (elige UNA opción)

### Opción A: Tailscale (recomendada)

Funciona aunque cada uno esté en una red distinta (su casa, datos del celular o la WiFi de la U).

1. Descarga e instala Tailscale en cada laptop: <https://tailscale.com/download>
2. Inicia sesión. Lo más simple es que **todos usen la misma cuenta del grupo** (por ejemplo, un Gmail creado para el proyecto).
3. Cada laptop recibe una IP que empieza con **100.** (se ve en el ícono de Tailscale).

### Opción B: Radmin VPN

Es gratis y no pide cuenta.

1. Instálalo en cada laptop: <https://www.radmin-vpn.com>
2. Una persona va a **Red → Crear red** (nombre y contraseña). Los demás van a **Red → Unirse a una red existente**.
3. Cada laptop recibe una IP que empieza con **26.**

### Opción C: la misma WiFi

Todos se conectan al **mismo router** o al **hotspot de un celular**, y usan la IP de su WiFi (`192.168.x.x`).

> La WiFi de la universidad suele **bloquear** la comunicación entre laptops. Si no funciona, usa la opción A o B.

## Paso 2 — Abrir los puertos (solo una vez, en las laptops que tienen nodo)

Abre PowerShell **como administrador**, entra a la carpeta del proyecto y ejecuta:
```powershell
# Permitir que las otras laptops se conecten a los puertos 5431-5436 y al panel web 8080 (firewall de Windows)
.\demo.ps1 red-firewall
```

## Paso 3 — Encender tu nodo y compartir tu IP

`red-nodo` pide **usuario y clave** (ver [PANEL_Y_ACCESO.md](PANEL_Y_ACCESO.md)): solo puede encender un nodo su **operador** o un **ADMIN**. Como el registro de trabajadores está en La Paz, **La Paz enciende primero**:

```powershell
# (1) Laptop de La Paz: encender La Paz (pide usuario y clave: angelica o sergio)
.\demo.ps1 red-nodo lapaz
```
La Paz manda su IP al grupo. Cada uno de los demás crea `red.env` con **al menos** la línea `NODO1_HOST=<IP de La Paz>` (el archivo completo se arma en el paso 4) y luego:

```powershell
# (2) Cada laptop con nodo: encender SOLO su nodo (ejemplo: Beni; pide usuario y clave: roberto)
.\demo.ps1 red-nodo beni
# Ver la IP de esta laptop para pasarla al grupo
.\demo.ps1 red-ip
```
Manda tu IP al grupo de WhatsApp. Si alguien que no es el operador de Beni intenta encenderlo, aparece `PERMISO DENEGADO` y queda registrado en La Paz.

## Paso 4 — Crear `red.env` (el mismo archivo en TODAS las laptops)

Una persona arma el archivo con las IP de todos y lo pasa por WhatsApp. Cada integrante lo guarda en la carpeta del proyecto con el nombre `red.env`.
```powershell
# Crear red.env a partir del ejemplo
Copy-Item red.env.ejemplo red.env
# Abrirlo para poner las IP de cada laptop
notepad red.env
```
Ejemplo:
```
NODO1_HOST=100.101.1.1    # La Paz
NODO2_HOST=100.101.1.2    # Santa Cruz
NODO3_HOST=100.101.1.3    # Cochabamba
NODO4_HOST=100.101.1.4    # Tarija y Chuquisaca
NODO5_HOST=100.101.1.5    # Oruro y Potosí
NODO6_HOST=100.101.1.6    # Beni y Pando
```
Los puertos son fijos (La Paz 5431, Santa Cruz 5432 … Beni 5436): no hace falta escribirlos.

## Paso 5 — Comprobar la conexión

> Para usar `monitor`, `sql`, `traspaso`, etc. cada laptop necesita una sesión abierta: `.\demo.ps1 login` (la abre `red-nodo` automáticamente).

Desde cualquier laptop:
```powershell
# Panel en vivo: los 6 nodos deben aparecer EN LINEA (Ctrl + C para salir)
.\demo.ps1 monitor
```
Si un nodo sale CAÍDO, revisa la sección "Problemas frecuentes".

## Paso 6 — Configurar el sistema distribuido (SOLO la laptop de La Paz)

Cuando los 6 nodos estén EN LÍNEA:
```powershell
# Suscribir los nodos al catálogo, cargar las 50.000 ventas y crear las vistas (todo por la red)
.\demo.ps1 red-configurar
```
Al final debe aparecer la tabla de ventas por nodo, `50000` y **SISTEMA DISTRIBUIDO LISTO**.

---

## Guion para la presentación en red

Cada laptop deja abierta una terminal con `.\demo.ps1 monitor` y usa **otra terminal** para los comandos.

**1. Todo en línea.** Muestren los monitores: 6/6 EN LÍNEA en todas las pantallas.

**2. Transparencia (laptop del analista):**
```powershell
# Contar las ventas de las 6 laptops con una sola consulta
.\demo.ps1 sql lapaz "SELECT nodo_origen, count(*) FROM ventas_nacionales GROUP BY 1 ORDER BY 1;"
```

**3. Replicación en vivo (laptop de La Paz):**
```powershell
# Cambiar el precio del producto 10: en todos los monitores cambia la columna PRECIO P10
.\demo.ps1 catalogo 10 99.90
```

**4. Caída REAL de Beni.** El compañero de Beni **desconecta su VPN** (o su WiFi). En todos los monitores, Beni pasa a CAÍDO y su réplica a DESCONECTADA.

**5. Autonomía local (laptop de Beni, desconectada):**
```powershell
# Beni sigue vendiendo aunque no tenga red
.\demo.ps1 venta beni
```

**6. Consistencia eventual (laptop de La Paz, con Beni todavía caído):**
```powershell
# Cambiar otra vez el precio: Beni no lo recibe porque está desconectado
.\demo.ps1 catalogo 10 5.00
```
Beni vuelve a conectar su VPN: en unos segundos su monitor muestra `5.00` y la réplica vuelve a "al dia".

**7. 2PC entre tres laptops (laptop del coordinador):**
```powershell
# Traspaso 2PC: mover 5 unidades del producto 10 de Santa Cruz a Beni
.\demo.ps1 traspaso SC BE 10 5
```
El coordinador está en una laptop, Santa Cruz en otra y Beni en otra: es una transacción distribuida real.

**8. Beni se cae a mitad del traspaso (laptop del coordinador):**
```powershell
# Traspaso con pausa de 20 s: en la pausa, el compañero de Beni desconecta su VPN
.\demo.ps1 caida-traspaso
```
Santa Cruz vota SÍ, Beni no responde, y el coordinador hace **ROLLBACK automático en Santa Cruz**.

---

## Página web de monitoreo en modo red

Cada laptop puede abrir el panel web con:
```powershell
# Encender el panel web de ESTA laptop (usa red.env para ver los nodos de las demas)
.\demo.ps1 panel
```
- Todos ven los **6 nodos** (los de otras laptops aparecen con ubicación *otra computadora* y su IP).
- Los botones **Cortar red / Apagar** solo funcionan con los nodos de **esa** laptop: el compañero de Beni simula la caída desde **su** panel, y todos los demás paneles lo ven caer.
- Si un compañero desconecta su VPN, su base de datos aparece **PC NO CONECTADA** (rojo). Si solo apaga su nodo, aparece **BD APAGADA** (ámbar).
- Desde otra laptop se puede ver un panel ajeno en `http://<IP-de-esa-laptop>:8080`.

Detalles en [PANEL_Y_ACCESO.md](PANEL_Y_ACCESO.md).

## Cómo funciona por dentro

- **`red.env`** dice en qué IP está cada nodo. El puerto de cada nodo es 5430 + número.
- **`demo.ps1`** revisa qué nodos están en esta laptop. Los que están aquí se usan directo; los que están en otra laptop se contactan por **IP y puerto**.
- **`red-configurar`** ejecuta el mismo `configurar.sh` de siempre, pero con las IP: las suscripciones de replicación apuntan a la IP de La Paz, y postgres_fdw apunta a la IP de cada nodo.
- **El coordinador 2PC** recibe la IP de cada nodo y tiene **límites de tiempo** en cada fase, para detectar un nodo que dejó de responder.
- **En una laptop sin nodo**, `demo.ps1` enciende un contenedor pequeño (`bolivia_cliente`) que solo sirve para consultar a los demás.
- **Cada monitor muestra el sistema desde SU laptop.** Si Beni se desconecta, en su propia pantalla Beni sigue EN LÍNEA y los otros 5 aparecen CAÍDOS. Es exactamente lo que pasa en una partición de red real.

## Problemas frecuentes

| Problema | Solución |
|---|---|
| Un nodo sale **PC NO CONECTADA** | En esa laptop: ¿Tailscale conectado? ¿Docker Desktop abierto? ¿Hizo el Paso 2 (firewall)? |
| Un nodo sale **BD APAGADA** | La laptop sí está conectada: falta `.\demo.ps1 red-nodo <su nodo>` |
| Probar si se llega a una laptop | `Test-NetConnection 100.101.1.6 -Port 5436` debe decir `TcpTestSucceeded : True` |
| `red-configurar` dice que un nodo no responde | Revisa la IP de ese nodo en `red.env` y que el monitor lo muestre EN LÍNEA |
| La IP de alguien cambió | Corrige `red.env` en **todas** las laptops. Si ya estaba configurado, vuelvan a empezar (fila siguiente) |
| Empezar de cero en modo red | En cada laptop con nodo: `docker compose down -v` y luego `.\demo.ps1 red-nodo <nodo>`. Después, en La Paz: `.\demo.ps1 red-configurar` |
| Volver al modo de una sola PC | Borra `red.env` (`Remove-Item red.env`) y ejecuta `.\demo.ps1 reiniciar` |
| `cortar` dice que el nodo está en otra computadora | Es correcto: en modo red, cada uno corta su propio nodo (mejor: desconectando la VPN) |

> **Seguridad:** la contraseña de los nodos (`bolivia123`) viaja dentro de la VPN. Está bien para la demostración; en producción se usarían contraseñas propias y conexiones cifradas (SSL).
