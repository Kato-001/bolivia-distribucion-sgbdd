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

## Requisitos

- En cada laptop: **Docker Desktop** abierto y el proyecto actualizado (`git pull`).
- Todas conectadas a la misma VPN o a la misma red WiFi.
- Unos 30 minutos la primera vez.

## Reparto sugerido

| Laptop | Integrante | Nodo | Comando para encender |
|---|---|---|---|
| 1 | Angelica | La Paz | `.\demo.ps1 red-nodo lapaz` |
| 2 | Ana Carolina | Santa Cruz | `.\demo.ps1 red-nodo santacruz` |
| 3 | Daniel | Cochabamba | `.\demo.ps1 red-nodo cochabamba` |
| 4 | Annett | Tarija y Chuquisaca | `.\demo.ps1 red-nodo tarija` |
| 5 | Brayan | Oruro y Potosí | `.\demo.ps1 red-nodo oruro` |
| 6 | Roberto | Beni y Pando | `.\demo.ps1 red-nodo beni` |
| 7 | Carlos | Coordinador 2PC (sin nodo) | — |
| 8 | Luis Miguel / Sergio | Monitor y consultas del analista (sin nodo) | — |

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
- Si un compañero desconecta su VPN, su nodo aparece **CAIDO** en todos los paneles.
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
| Un nodo sale CAÍDO en el monitor | En la laptop de ese nodo: ¿Docker Desktop abierto? ¿VPN conectada? ¿Hizo el Paso 2 (firewall)? |
| Probar si se llega a una laptop | `Test-NetConnection 100.101.1.6 -Port 5436` debe decir `TcpTestSucceeded : True` |
| `red-configurar` dice que un nodo no responde | Revisa la IP de ese nodo en `red.env` y que el monitor lo muestre EN LÍNEA |
| La IP de alguien cambió | Corrige `red.env` en **todas** las laptops. Si ya estaba configurado, vuelvan a empezar (fila siguiente) |
| Empezar de cero en modo red | En cada laptop con nodo: `docker compose down -v` y luego `.\demo.ps1 red-nodo <nodo>`. Después, en La Paz: `.\demo.ps1 red-configurar` |
| Volver al modo de una sola PC | Borra `red.env` (`Remove-Item red.env`) y ejecuta `.\demo.ps1 reiniciar` |
| `cortar` dice que el nodo está en otra computadora | Es correcto: en modo red, cada uno corta su propio nodo (mejor: desconectando la VPN) |

> **Seguridad:** la contraseña de los nodos (`bolivia123`) viaja dentro de la VPN. Está bien para la demostración; en producción se usarían contraseñas propias y conexiones cifradas (SSL).
