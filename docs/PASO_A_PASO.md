# Guía paso a paso: instalar, conectar, monitorear y presentar

Esta es la **única guía** del proyecto. Síguela en orden: primero se instala, después se conectan las computadoras por VPN, se encienden los nodos y se ve en la página web que todo está conectado y en línea. Al final está el guion de la presentación.

| Parte | Qué se hace | Quién |
|---|---|---|
| [1. Instalar](#1-instalar-una-sola-vez-en-cada-laptop) | WSL, Docker Desktop, Git y el proyecto | Todos, una sola vez |
| [2. Usuarios y permisos](#2-usuarios-y-permisos) | Quién puede entrar y qué puede hacer | Leerlo todos |
| [3. Conectar las computadoras por VPN](#3-conectar-las-computadoras-por-vpn) | Tailscale, IP, `red.env`, encender cada nodo | Todos |
| [4. Encender y apagar nodos con comandos](#4-encender-y-apagar-nodos-con-comandos) | La central enciende o apaga todos; cada uno el suyo | Central y compañeros |
| [5. Ver si está conectado y en línea](#5-ver-si-está-conectado-y-en-línea-página-web-y-monitor) | Página web y monitor de PowerShell | Central (se proyecta) |
| [6. Trabajar desde VS Code](#6-trabajar-desde-vs-code) | SQLTools: consultar y modificar cada base de datos | Todos |
| [7. Demostración paso a paso](#7-demostración-paso-a-paso) | Guion de la presentación (pasos 0 a 31) | Central |
| [8. Problemas frecuentes y comandos de Docker](#8-problemas-frecuentes-y-comandos-de-docker) | Soluciones rápidas | Todos |

Las explicaciones teóricas y las preguntas del ingeniero están en [PREGUNTAS_DEFENSA.md](PREGUNTAS_DEFENSA.md).

```
   Laptop 1 - CENTRAL (Sergio)    Laptop 2 (Ana Carolina)         Laptop 6 (Brayan)
  ┌─────────────────────────┐    ┌──────────────────────┐       ┌──────────────────────┐
  │ nodo1_lapaz  :5431      │    │ nodo2_santacruz :5432│  ...  │ nodo6_beni     :5436 │
  │ página web   :8080      │    │ panel (agente) :8080 │       │ panel (agente) :8080 │
  └───────────┬─────────────┘    └──────────┬───────────┘       └──────────┬───────────┘
              └──────────────────── VPN Tailscale (IP 100.x.x.x) ──────────┘
```

---

## 1. Instalar (una sola vez, en cada laptop)

> Requisitos: Windows 10 u 11 de 64 bits, al menos 8 GB de RAM y unos 5 GB libres. La primera vez tarda de 20 a 30 minutos, sobre todo por las descargas.

### Paso 1.1 — Instalar WSL 2 (el "Linux" que usa Docker)
1. Tecla **Windows** → escribe `powershell` → **clic derecho → Ejecutar como administrador**.
2. Ejecuta:
   ```powershell
   # Instalar WSL 2, el 'Linux' que usa Docker (como administrador)
   wsl --install
   ```
3. **Reinicia la PC** (obligatorio). Si se abre Ubuntu pidiendo usuario y contraseña, pon unos sencillos (`equipo` / `1234`).

> Si sale un error de **virtualización** o **BIOS**: entra a la BIOS (F2, F10 o Supr al encender) y activa **Intel VT-x** o **AMD-V / SVM**.

### Paso 1.2 — Instalar Docker Desktop
1. Descárgalo de <https://www.docker.com/products/docker-desktop/> (**AMD64** para Intel o AMD; **ARM64** solo para Snapdragon).
2. Instálalo con las opciones por defecto (**WSL 2**).
3. Ábrelo y espera a que abajo a la izquierda diga **Engine running**.
4. En una PowerShell **nueva** (normal):
   ```powershell
   # Comprobar que Docker y Docker Compose están instalados
   docker --version
   docker compose version
   ```

### Paso 1.3 — Instalar Git y descargar el proyecto
1. Instala Git desde <https://git-scm.com/download/win> (opciones por defecto).
2. En PowerShell:
   ```powershell
   # Descargar el proyecto en el Escritorio y entrar a su carpeta
   cd $HOME\Desktop
   git clone https://github.com/Kato-001/bolivia-distribucion-sgbdd.git
   cd bolivia-distribucion-sgbdd
   ```
   Si ya lo tenías descargado, solo actualízalo: `git pull`.

### Paso 1.4 — Permitir los scripts de PowerShell (una vez)
```powershell
# Permitir ejecutar scripts de PowerShell (responde S)
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

### Paso 1.5 — Probar todo en una sola PC (opcional, recomendado)
Antes de conectarse por VPN, cada uno puede comprobar que el proyecto funciona en su laptop, con los 6 nodos en la misma PC:
```powershell
# Pide usuario y clave; enciende los 6 nodos y carga los 50.000 datos (la primera vez, 2 o 3 minutos)
.\demo.ps1 iniciar
```
Al final debe aparecer la tabla de ventas por nodo, `50000` y **SISTEMA DISTRIBUIDO LISTO.** Para apagarlo: `.\demo.ps1 apagar todos`.

> Si vas a trabajar en modo red (Parte 3), **antes** de empezar borra lo de esta prueba con `docker compose down -v`, para que cada laptop tenga solo su propio nodo.

---

## 2. Usuarios y permisos

Solo entran los **trabajadores registrados** en el nodo central (La Paz, tabla `trabajadores`). La clave se guarda **cifrada** con bcrypt (`crypt()` de `pgcrypto`). Cada intento, permitido o denegado, queda en la bitácora `accesos` de La Paz.

| Usuario | Integrante | Rol | Nodo / función | Clave inicial |
|---|---|---|---|---|
| `sergio` | Estaca Paco Sergio | **ADMIN** | **Central**: La Paz + página web. Enciende y apaga **todos** los nodos | `bolivia2026` |
| `angelica` | Aguilera Malale Angelica Alejandra | OPERADOR | 5 - Oruro y Potosí | `bolivia2026` |
| `ana` | Añez Moreno Ana Carolina | OPERADOR | 2 - Santa Cruz (junto con Carlos) | `bolivia2026` |
| `daniel` | Candia Garvizu Daniel Esteban | OPERADOR | 3 - Cochabamba | `bolivia2026` |
| `annett` | Cruz Rojas Annett Alejandra | OPERADOR | 4 - Tarija y Chuquisaca (junto con Roberto) | `bolivia2026` |
| `brayan` | Lopez Rodriguez Brayan | OPERADOR | 6 - Beni y Pando | `bolivia2026` |
| `roberto` | Torrez Escalante Roberto | OPERADOR | 4 - Tarija y Chuquisaca | `bolivia2026` |
| `carlos` | Villagra Siles Carlos Andres | OPERADOR | 2 - Santa Cruz | `bolivia2026` |
| `luis` | Vallejos Aquino Luis Miguel | ANALISTA | Consultas y auditoría | `bolivia2026` |
| `admin` | Administrador del sistema | ADMIN | Respaldo | `admin123` |

| Rol | Puede | No puede |
|---|---|---|
| **ADMIN** | Todo: encender y apagar **cualquier nodo** (también los de otras laptops), reiniciar, presentación guiada, registrar trabajadores | — |
| **OPERADOR** | En **su** nodo: `encender`, `apagar`, `venta`, `cortar`, `reconectar`, `sql`, `psql`, `mas-ventas`. En los demás: solo `SELECT`. El de La Paz además cambia precios | Tocar nodos ajenos, traspasos 2PC, reiniciar |
| **COORDINADOR** | `traspaso`, `caida-traspaso`, `recuperar`, `stock`, consultas de lectura | Modificar nodos |
| **ANALISTA** | `estado`, `monitor`, `stock`, consultas de lectura, ver la bitácora en la web | Cualquier cambio |

```powershell
# Iniciar sesion (dura 8 horas); ver quien la tiene; cerrarla
.\demo.ps1 login
.\demo.ps1 quien
.\demo.ps1 logout
# Ver los ultimos 15 accesos (permitidos y denegados) guardados en La Paz
.\demo.ps1 sql lapaz "SELECT fecha_hora, usuario, equipo, accion, resultado, motivo FROM accesos ORDER BY id_acceso DESC LIMIT 15;"
```

| Situación | Resultado |
|---|---|
| Usuario que no existe / clave incorrecta | `ACCESO DENEGADO: Usuario no registrado` / `Clave incorrecta` |
| Trabajador con IP fija entrando desde otra PC | `ACCESO DENEGADO: Computadora no autorizada (IP permitida: ...)` |
| Comando que su rol no permite | `PERMISO DENEGADO para ana (rol OPERADOR): ...` |

**Una IP = una computadora de un trabajador.** El ADMIN puede fijar desde qué laptop entra cada uno (página web → *Registro de trabajadores* → *Editar* → *IP permitida*), con la IP de la VPN que da `.\demo.ps1 red-ip`. Si está vacía, puede entrar desde cualquiera.

> Las claves son de laboratorio; el ADMIN puede cambiarlas desde la página web.

---

## 3. Conectar las computadoras por VPN

Cada integrante corre **su nodo en su propia laptop**, y todas se conectan por una **VPN**. La VPN crea una red privada por internet: cada laptop recibe una IP fija (`100.x.x.x`) y las demás llegan a ella esté donde esté (su casa, datos del celular o la WiFi de la U).

| Laptop | Integrante | Nodo que corre | Usuario |
|---|---|---|---|
| 1 (**central**) | Sergio | La Paz + página web | `sergio` (ADMIN) |
| 2 | Villagra Siles Carlos Andres | Santa Cruz | `carlos` |
| 3 | Daniel | Cochabamba | `daniel` |
| 4 | Torrez Escalante Roberto | Tarija y Chuquisaca | `roberto` |
| 5 | Aguilera Malale Angelica Alejandra | Oruro y Potosí | `angelica` |
| 6 | Lopez Rodriguez Brayan | Beni y Pando | `brayan` |
| 7, 8, 9 | Annett, Ana Carolina, Luis | Sin nodo propio: entran desde su laptop con su usuario | `annett`, `ana`, `luis` |

> Si hay menos laptops, una puede correr varios nodos: `.\demo.ps1 red-nodo tarija oruro` (en `red.env` esos nodos llevan la misma IP).

### Paso 3.1 — Instalar Tailscale (todos)
1. Descárgalo e instálalo: <https://tailscale.com/download> (Windows).
2. Inicia sesión con la **cuenta del grupo** (todos la misma, por ejemplo un Gmail creado para el proyecto).
3. El ícono de Tailscale (junto al reloj) debe decir **Connected**.

> Otras opciones: **Radmin VPN** (<https://www.radmin-vpn.com>, gratis y sin cuenta: uno hace *Red → Crear red* y los demás *Unirse*; las IP empiezan con `26.`) o **la misma WiFi** (router o hotspot del celular, IP `192.168.x.x`). La WiFi de la universidad suele bloquear la conexión entre laptops.

### Paso 3.2 — Abrir el firewall (una vez, en las 6 laptops con nodo)
PowerShell **como administrador**, dentro de la carpeta del proyecto:
```powershell
# Permite los puertos 5431-5436 (nodos) y 8080 (página/agente), y el ping (para saber si la PC esta conectada)
.\demo.ps1 red-firewall
```

### Paso 3.3 — Ver tu IP y mandarla al grupo
```powershell
# Muestra las IP de esta laptop: la que empieza con 100. es la de Tailscale
.\demo.ps1 red-ip
```
Manda al grupo de WhatsApp la IP **100.x.x.x**.

### Paso 3.4 — Crear `red.env` (el mismo archivo en todas las laptops)
Sergio arma el archivo con las 6 IP y lo pasa por WhatsApp. Cada uno lo guarda en la carpeta del proyecto con el nombre `red.env`:
```powershell
# Crear red.env a partir del ejemplo y abrirlo para poner las IP
Copy-Item red.env.ejemplo red.env
notepad red.env
```
```
NODO1_HOST=100.101.1.1    # La Paz (Sergio)
NODO2_HOST=100.101.1.2    # Santa Cruz (Ana Carolina)
NODO3_HOST=100.101.1.3    # Cochabamba (Daniel)
NODO4_HOST=100.101.1.4    # Tarija (Roberto)
NODO5_HOST=100.101.1.5    # Oruro (Angelica)
NODO6_HOST=100.101.1.6    # Beni (Brayan)
```
Los puertos son fijos: La Paz 5431, Santa Cruz 5432 … Beni 5436 (5430 + número de nodo). `red.env` no se sube a GitHub.

### Paso 3.5 — La central enciende La Paz y la página
En la laptop de **Sergio**:
```powershell
# Enciende La Paz (alli esta el registro de trabajadores); pide usuario y clave: sergio
.\demo.ps1 red-nodo lapaz
# Abre la pagina web de monitoreo
.\demo.ps1 panel
```
En la página, las demás bases de datos aparecen en **rojo: PC NO CONECTADA** (todavía no están en la VPN) o en **ámbar: BD APAGADA** (la laptop ya está conectada, pero su nodo no se encendió).

### Paso 3.6 — Cada compañero enciende SU nodo (la primera vez)
Cada uno, en su laptop, con su usuario (ejemplo: Brayan):
```powershell
# Crea y enciende SOLO el nodo de Beni en esta laptop; pide usuario y clave: brayan
.\demo.ps1 red-nodo beni
```
- En la página de Sergio, Beni pasa de ámbar a **verde: ACTIVA** (computadora conectada + base de datos encendida).
- `red-nodo` también deja encendido el **panel de esa laptop** (puerto 8080). Sirve de **agente**: por él, la central puede encender y apagar ese nodo después (Parte 4).
- Si alguien intenta encender un nodo que no es el suyo: `PERMISO DENEGADO`, y queda registrado en La Paz.

### Paso 3.7 — Configurar el sistema distribuido (solo Sergio, una vez)
Cuando las 6 bases de datos estén en verde:
```powershell
# Suscribe los nodos al catalogo, carga las 50.000 ventas y crea las vistas distribuidas (todo por la VPN)
.\demo.ps1 red-configurar
```
Debe terminar con la tabla de ventas por nodo, `50000` y **SISTEMA DISTRIBUIDO LISTO**. Desde aquí, los nodos ya quedan creados: los días siguientes solo se encienden (Parte 4).

---

## 4. Encender y apagar nodos con comandos

Se hace **con comandos** (para explicarle al ingeniero qué pasa); la página web también tiene botones, pero solo para verlo.

| Quién | Qué puede hacer | Comando |
|---|---|---|
| **Central** (Sergio, ADMIN) | Encender o apagar **todos** los nodos, estén en su laptop o en la de un compañero | `.\demo.ps1 encender todos` · `.\demo.ps1 apagar todos` |
| **Central** | Uno o varios nodos concretos | `.\demo.ps1 apagar beni` · `.\demo.ps1 encender beni oruro` |
| **Cada compañero** (OPERADOR) | Solo **su** nodo | Brayan: `.\demo.ps1 encender beni` · `.\demo.ps1 apagar beni` |
| Compañero con un nodo ajeno | Nada | `PERMISO DENEGADO ... Solo puede con su nodo` |

**Cómo funciona:**
1. El comando pide usuario y clave (si no hay sesión) y La Paz verifica el rol.
2. Si el nodo está **en esta laptop**, lo enciende o apaga con Docker.
3. Si está **en otra laptop**, se lo pide por la VPN al **panel de esa laptop** (`http://100.x.x.x:8080`). Ese panel vuelve a verificar usuario, clave y rol contra La Paz antes de hacerlo.
4. Al encender, La Paz va **primero** (verifica a los trabajadores); al apagar, La Paz va **al final**.
5. Todo queda en la bitácora `accesos` de La Paz.

Ejemplo (central):
```
PS> .\demo.ps1 apagar todos
=== Apagando: nodo2_santacruz, nodo3_cochabamba, nodo4_tarija, nodo5_oruro, nodo6_beni, nodo1_lapaz ===
  Nodo 2 - Santa Cruz    100.101.1.2            APAGADO (por la VPN)
  ...
  Nodo 1 - La Paz        esta computadora       APAGADO
6 de 6 nodos apagado. Miralo en la pagina (.\demo.ps1 panel) o en .\demo.ps1 monitor
```

### Prueba para hacer juntos
1. Todos con Tailscale **Connected** y Docker Desktop abierto. Sergio con la página abierta (`.\demo.ps1 panel`).
2. **Sergio** apaga las 5 regionales (La Paz queda encendida porque ahí se verifica a los trabajadores): `.\demo.ps1 apagar santacruz cochabamba tarija oruro beni`. En la página, las 5 pasan a **ámbar BD APAGADA**: la computadora sigue conectada, pero su base de datos no.
3. **Brayan:** `.\demo.ps1 encender beni` → Beni pasa a **verde** en la página de Sergio.
4. **Brayan:** `.\demo.ps1 apagar santacruz` → `PERMISO DENEGADO` (no es su nodo).
5. **Sergio:** `.\demo.ps1 encender todos` → las 6 en verde.
6. **Brayan desconecta Tailscale** → Beni pasa a **rojo PC NO CONECTADA**. Lo vuelve a conectar → verde.
7. Ver la bitácora: `.\demo.ps1 sql lapaz "SELECT fecha_hora, usuario, accion, resultado FROM accesos ORDER BY id_acceso DESC LIMIT 10;"`

> Si la central dice `NO SE PUDO: no responde http://100.x.x.x:8080`: esa laptop no está en la VPN, tiene Docker cerrado o nunca ejecutó `red-nodo` (que deja su panel encendido). Si dice `corre en otra computadora`, el nodo nunca se creó en esa laptop: su dueño ejecuta una vez `.\demo.ps1 red-nodo <su nodo>`.

---

## 5. Ver si está conectado y en línea (página web y monitor)

### En la página web (lo que se proyecta)
```powershell
# Abrir la pagina (http://localhost:8080); se entra con el usuario y clave de trabajador
.\demo.ps1 panel
```
Desde otra laptop de la VPN se abre con `http://<IP de la central>:8080`.

Cada base de datos muestra **dos cosas por separado**: la **computadora** (CONECTADA / NO CONECTADA, con su IP) y la **base de datos** (ENCENDIDA / APAGADA). Arriba dice, por ejemplo, `5/6 computadoras conectadas | 4/6 bases de datos activas`.

| Color | Dice | Significa | Qué hacer |
|---|---|---|---|
| 🟢 Verde | **ACTIVA** | Computadora conectada y base de datos encendida | Nada |
| 🟠 Ámbar | **BD APAGADA** | La laptop está en la VPN, pero su nodo no está encendido | `.\demo.ps1 encender <nodo>` |
| 🔴 Rojo | **PC NO CONECTADA** | No se llega a esa laptop | Revisar Tailscale (*Connected*), Docker Desktop abierto y `red-firewall` |

**¿Cómo lo sabe?** Si la base de datos no responde, la página prueba el puerto: si la laptop **rechaza** la conexión, está conectada pero sin PostgreSQL (ámbar). Si no hay respuesta, hace **ping**; si tampoco contesta, la laptop no está conectada (rojo). Por eso `red-firewall` también permite el ping.

| Sección de la página | Qué se ve |
|---|---|
| **Mapa de Bolivia** | Cada base de datos en su ciudad (verde, ámbar o rojo) y su enlace con La Paz |
| **Operaciones por segundo** | Gráfica en vivo (últimos 3 minutos): filas insertadas, modificadas o borradas por segundo en cada base de datos |
| **Registros por base de datos** | Barras con el total de registros de cada una |
| **Tarjetas** | Responsable, computadora, base de datos y registros de cada tabla |
| **Actividad en vivo** | Cada modificación (desde PowerShell, VS Code, pgAdmin o DBeaver), las últimas ventas del país y los eventos (`Computadora de Beni: CONECTADA`) |
| **Conexiones activas** | Quién está conectado a cada nodo: replicación, consultas FDW, coordinador 2PC y trabajadores (`brayan@100.101.1.6`) |
| **Transacción 2PC** | Traspaso normal o con caída del destino, con la salida en vivo |
| **Registro de trabajadores** (ADMIN) y **Bitácora** (ADMIN y ANALISTA) | Alta, edición, IP permitida; últimos accesos |

### En PowerShell (el mismo estado, en texto)
```powershell
# Monitor en vivo de los 6 nodos (se actualiza cada 3 s; Ctrl + C para salir)
.\demo.ps1 monitor
```
```
 NODO                 UBICACION              ESTADO             VENTAS PRECIO P10    RESP.  CATALOGO (replica)
 Nodo 1 - La Paz      esta PC                EN LINEA            11000       5.00    12 ms  maestro (publica)
 Nodo 5 - Oruro       100.101.1.5:5435       BD APAGADA              -          -        -  DESCONECTADA
 Nodo 6 - Beni        100.101.1.6:5436       PC NO CONECTADA         -          -        -  DESCONECTADA
 Computadoras conectadas: 5/6   Bases de datos en linea: 4/6
```

### Probar que las modificaciones se ven
Cada uno modifica **su** base de datos (desde VS Code, Parte 6, o desde PowerShell con `.\demo.ps1 venta beni`). En la página de la central aparece al instante: pico en la gráfica, *Modificaciones detectadas* (`BD Beni: ventas +1 nuevas`), la venta en *Últimas ventas* y el registro sube en su tarjeta. En el `monitor` sube la columna VENTAS.

> Cada laptop ve el sistema **desde sí misma**: si Beni se desconecta, en su propia pantalla los otros 5 aparecen caídos. Es lo que pasa en una partición de red real.

---

## 6. Trabajar desde VS Code

### Paso 6.1 — Instalar SQLTools (una vez)
Al abrir la carpeta del proyecto, VS Code avisa *"Este espacio de trabajo tiene extensiones recomendadas"* → **Instalar todo** (SQLTools y SQLTools PostgreSQL Driver). Si no aparece: Extensiones (Ctrl+Shift+X) → `SQLTools PostgreSQL` → Instalar.

### Paso 6.2 — Conectarse a un nodo
1. Barra izquierda → icono de **SQLTools** (un cilindro).
2. Ya están las 6 conexiones (`Nodo 1 - La Paz` … `Nodo 6 - Beni`, en `.vscode/settings.json`).
3. Clic en el nodo → se conecta. Si aparece el icono de conectado, **ese nodo está en línea**.

**En modo red:** tu propio nodo queda con `"server": "localhost"`. Para entrar al nodo de otra laptop, en `.vscode/settings.json` cambia su `"server"` por la IP de la VPN de esa laptop (el puerto no cambia).

### Paso 6.3 — Ejecutar consultas
En `consultas/` hay un archivo por nodo con consultas listas (`nodo1_lapaz.sql` … `nodo6_beni.sql`). Abre el de tu nodo, pon el cursor en una consulta y presiona **Ctrl+E Ctrl+E**. El resultado sale en una pestaña al lado.

Prueba: en `nodo6_beni.sql` ejecuta `SELECT registrar_venta(...)` y mira la página: aparece `BD Beni: ventas +1 nuevas`, la venta en verde, y en *Conexiones* `Programa externo (VS Code SQLTools u otro)`.

### Paso 6.4 — Ejecutar los comandos sin escribirlos
Menú **Terminal → Run Task...**:

| Tarea | Equivale a |
|---|---|
| 1. Iniciar sistema / 2. Iniciar sesión | `.\demo.ps1 iniciar` / `login` |
| 3. Abrir página web / 4. Estado / 5. Monitor en vivo | `panel` / `estado` / `monitor` |
| 6 / 7. Cortar / Reconectar un nodo | `cortar <nodo>` / `reconectar <nodo>` |
| 8. Venta local en un nodo | `venta <nodo>` |
| 9. Traspaso 2PC / 10. Caída de Beni a mitad del traspaso | `traspaso SC BE 10 5` / `caida-traspaso` |
| 11 / 12. Quién tiene la sesión / Cerrar sesión | `quien` / `logout` |
| 13 / 14. Encender / Apagar nodo (la central puede `todos`) | `encender <nodo o todos>` / `apagar <nodo o todos>` |

### pgAdmin o DBeaver (opcional)
También sirven: host `localhost` (o la IP de la VPN de otra laptop), puerto `5430 + número de nodo`, base `bolivia`, usuario `postgres`, clave `bolivia123`. Tiene que ser **PostgreSQL**, no MySQL ni MariaDB.

> SQLTools, pgAdmin y DBeaver entran **directo** con el usuario `postgres`: no pasan por el usuario de trabajador, así que ahí no se aplican los roles (en producción cada trabajador tendría su propio usuario de PostgreSQL). Las reglas del sistema distribuido **sí** se aplican: guardar una venta de La Paz en Santa Cruz o cambiar un precio en una réplica da error.

---

## 7. Demostración paso a paso

Guion de la presentación, **en orden**. Cada paso tiene el comando, **qué hace** y **qué debe aparecer**. Funciona igual en una sola PC o en modo red (desde la central).

> Escribe **un comando a la vez**. Antes de cada paso puedes escribir `cls` para limpiar la pantalla.

### ⭐ Modo presentación (recomendado): las explicaciones aparecen en la terminal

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

### Escribir comentarios a mano en la terminal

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

### PREPARACIÓN (el día anterior)

#### Paso 0 — Dejar el sistema limpio
```powershell
# BORRAR todos los datos y crear el sistema de nuevo desde cero (pide confirmar con s)
.\demo.ps1 reiniciar
```
> En modo red, en vez de este paso se usa la fila *Empezar de cero en modo red* de la Parte 8.

**Qué hace:** borra todos los datos y vuelve a crear los 6 nodos desde cero, con exactamente 50.000 ventas. Primero pide **usuario y clave de un ADMIN** (`sergio` / `bolivia2026` o `admin` / `admin123`) y luego `Continuar? (s/n)`: escribe `s`.
**Debe aparecer:** al final, `SISTEMA DISTRIBUIDO LISTO.` (tarda unos 3 minutos).

---

### EL DÍA DE LA PRESENTACIÓN

#### Paso 1 — Encender los nodos (con usuario y clave)
Abre **Docker Desktop** y espera a que diga *Engine running*. Luego:
```powershell
# Pide usuario y clave; si el trabajador esta registrado, enciende los 6 nodos (los datos se conservan)
.\demo.ps1 iniciar
```
**Qué hace:** primero enciende solo La Paz, donde está el registro de trabajadores, y pide **usuario y clave**. Si el trabajador no está registrado, **no entra** y La Paz se vuelve a apagar. Si está registrado, enciende los 6 servidores.
**Debe aparecer:** `ACCESO PERMITIDO. Bienvenido(a), Estaca Paco Sergio (rol ADMIN)` y al final `SISTEMA DISTRIBUIDO LISTO.`
**Usuario para presentar:** `sergio` (clave `bolivia2026`) o `admin` (clave `admin123`). La presentación guiada requiere rol ADMIN.

> **En modo red** no se usa `iniciar`: la central ejecuta `.\demo.ps1 encender todos` (Parte 4) y comprueba en la página que las 6 estén en verde.

#### Paso 1b — Abrir la página web de monitoreo (opcional, recomendado)
```powershell
# Abrir el panel web: estado de los nodos, conexiones, trabajadores y simulacion de caidas
.\demo.ps1 panel
```
**Qué hace:** abre `http://localhost:8080` en el navegador. Se entra con el mismo usuario y clave. Déjalo abierto en una pantalla: cuando cortes un nodo, se pondrá en rojo solo. Ver la [Parte 5](#5-ver-si-está-conectado-y-en-línea-página-web-y-monitor).

---

### PARTE A — INFRAESTRUCTURA

#### Paso 2 — Ver los 6 servidores
```powershell
# Listar los 6 contenedores (servidores) y su estado
docker compose ps
```
**Qué hace:** lista los contenedores de Docker. Cada contenedor es un servidor PostgreSQL independiente.
**Debe aparecer:** 6 filas (`nodo1_lapaz` … `nodo6_beni`) con estado `Up (healthy)`.

#### Paso 3 — Ver que todos responden
```powershell
# Ver si los 6 nodos están en línea y cuántas ventas tiene cada uno
.\demo.ps1 estado
```
**Qué hace:** La Paz se conecta a los 6 nodos y cuenta cuántas ventas tiene cada uno.
**Debe aparecer:** los 6 nodos **EN LINEA**; entre todos suman **50.000** ventas.

---

### PARTE B — FRAGMENTACIÓN

#### Paso 4 — Cada nodo solo tiene sus ventas (horizontal)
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

#### Paso 5 — El sistema no deja romper la fragmentación
```powershell
# Intentar guardar una venta de La Paz en Santa Cruz (DEBE dar error: fragmentación)
.\demo.ps1 sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);"
```
**Qué hace:** intenta guardar una venta de **La Paz** en el servidor de **Santa Cruz**.
**Debe aparecer:** `ERROR ... chk_fragmento_ventas`. **Es correcto:** la regla `CHECK` lo impide.

#### Paso 6 — Clientes divididos por columnas (vertical)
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

### PARTE C — REPLICACIÓN

#### Paso 7 — El catálogo está copiado en todos los nodos
```powershell
# Contar los productos de la copia del catálogo en Oruro (replicación total)
.\demo.ps1 sql oruro "SELECT count(*) FROM productos_catalogo;"
```
**Qué hace:** cuenta los productos que tiene guardados Oruro.
**Debe aparecer:** `200`: Oruro tiene su propia copia completa del catálogo.

#### Paso 8 — La copia no se puede modificar
```powershell
# Intentar cambiar un precio en la copia de Beni (DEBE dar error: réplica de solo lectura)
.\demo.ps1 sql beni "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;"
```
**Qué hace:** intenta cambiar un precio en la copia de Beni.
**Debe aparecer:** `ERROR: El catalogo es una REPLICA de solo lectura...`. **Es correcto:** solo La Paz modifica precios (lo impide un *trigger*).

#### Paso 9 — Estado de la replicación
```powershell
# Ver si las 5 réplicas del catálogo están al día (bytes pendientes)
.\demo.ps1 sql lapaz "SELECT * FROM estado_replicacion;"
```
**Qué hace:** La Paz muestra a qué nodos les envía el catálogo y si están al día.
**Debe aparecer:** 5 nodos en `streaming` con `bytes_pendientes` = `0`, es decir, todos actualizados.

---

### PARTE D — TRANSPARENCIA Y CONSULTAS DISTRIBUIDAS

#### Paso 10 — Entrar a la consola de La Paz
```powershell
# Abrir la consola SQL del nodo La Paz (para salir: \q)
.\demo.ps1 psql lapaz
```
**Qué hace:** abre la consola SQL de La Paz, donde se escriben consultas directamente.
**Debe aparecer:** el cursor `bolivia=#`.

#### Paso 11 — La consulta del enunciado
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

#### Paso 12 — Optimización: solo se consulta el nodo necesario
```sql
-- Ver el plan de la consulta y el SQL que se envía al nodo remoto (push-down)
EXPLAIN (VERBOSE, COSTS OFF)
SELECT id_venta, total_bs FROM ventas_nacionales
WHERE departamento_id = 'SC' AND total_bs > 3500;
```
**Qué hace:** no ejecuta la consulta; muestra **cómo** la resolvería PostgreSQL.
**Debe aparecer:** solo `Foreign Scan on nodo2.ventas` (descarta los otros 5 nodos) y una línea `Remote SQL: ... WHERE ...`, que muestra que el filtro se hace **dentro** de Santa Cruz y solo viajan los resultados.

#### Paso 13 — Unir datos de dos nodos (JOIN distribuido)
```sql
-- JOIN distribuido: ventas de Tarija + crédito que está en La Paz
SELECT * FROM ventas_tarija_con_credito WHERE estado_credito <> 'ACTIVO' LIMIT 5;
```
**Qué hace:** une ventas de **Tarija** con datos de crédito de **La Paz** y muestra clientes con crédito suspendido o bloqueado.
**Debe aparecer:** ventas con `id_venta` que empieza en 4 (Tarija) junto a su `estado_credito`.

#### Paso 14 — Salir de la consola
```sql
-- Salir de la consola SQL y volver a PowerShell
\q
```
**Qué hace:** cierra la consola y vuelve a PowerShell.

---

### PARTE E — CAÍDA DE UN NODO Y AUTONOMÍA LOCAL

#### Paso 15 — Cortar la red de Beni
```powershell
# Simular que se corta el internet de Beni (sigue encendido, pero aislado)
.\demo.ps1 cortar beni
```
**Qué hace:** desconecta Beni de la red. Sigue **encendido**, pero aislado del resto del país, como si se cortara su internet.
**Debe aparecer:** `Red cortada: nodo6_beni esta aislado...`.

#### Paso 16 — Ver el estado con Beni caído
```powershell
# Ver si los 6 nodos están en línea y cuántas ventas tiene cada uno
.\demo.ps1 estado
```
**Qué hace:** La Paz intenta contactar a los 6 nodos.
**Debe aparecer:** Beni **SIN CONEXION**; los otros 5 siguen **EN LINEA**.

#### Paso 17 — Los demás siguen vendiendo
```powershell
# Registrar una venta local en Santa Cruz (usa solo datos de ese nodo)
.\demo.ps1 venta santacruz
```
**Qué hace:** registra una venta nueva en Santa Cruz: elige un cliente y un producto, descuenta el inventario y guarda la venta.
**Debe aparecer:** un `id_venta_nueva` y el contador de ventas subió en 1.

#### Paso 18 — Beni también sigue vendiendo, aislado
```powershell
# Registrar una venta local en Beni (usa solo datos de ese nodo)
.\demo.ps1 venta beni
```
**Qué hace:** registra una venta en Beni, que no tiene red.
**Debe aparecer:** la venta se guarda igual. Beni tiene todo lo que necesita localmente (**autonomía local**).

#### Paso 19 — Reporte nacional con un nodo caído
```powershell
# Contar ventas del país usando solo los nodos que responden (tolerante a fallos)
.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales_disponibles();"
```
**Qué hace:** cuenta las ventas del país usando solo los nodos que responden.
**Debe aparecer:** un aviso `Nodo 6 - Beni no disponible` y el total de los otros 5 nodos.

> ⚠️ **No reconectes Beni todavía**: el paso 20 lo necesita desconectado.

---

### PARTE F — CONSISTENCIA EVENTUAL

#### Paso 20 — Cambiar un precio con Beni desconectado
```powershell
# Cambiar el precio del producto 10 a Bs 99.90 en La Paz y ver cómo llega a los demás nodos
.\demo.ps1 catalogo 10 99.90
```
**Qué hace:** cambia el precio del producto **10** a **Bs 99.90** en La Paz y luego revisa el precio en los 6 nodos, 3 veces.
**Debe aparecer:** 5 nodos en **verde** con 99.90; Beni en **amarillo** con el precio viejo (5.00), porque está aislado.

#### Paso 21 — Reconectar Beni
```powershell
# Devolver Beni a la red
.\demo.ps1 reconectar beni
```
**Qué hace:** devuelve Beni a la red.
**Debe aparecer:** `Red restaurada`.

#### Paso 22 — Beni se pone al día solo
Espera unos 10 segundos:
```powershell
# Ver el precio del producto 10 en Beni
.\demo.ps1 sql beni "SELECT id_producto, nombre, precio_unitario FROM productos_catalogo WHERE id_producto = 10;"
```
**Qué hace:** consulta el precio del producto 10 en Beni.
**Debe aparecer:** **99.90**. Beni recibió automáticamente el cambio que le faltaba. (Si todavía sale 5.00, espera y repite.)

#### Paso 23 — Devolver el precio original
```powershell
# Cambiar el precio del producto 10 a Bs 5.00 en La Paz y ver cómo llega a los demás nodos
.\demo.ps1 catalogo 10 5.00
```
**Qué hace:** restaura el precio a Bs 5.00 en todo el país.

---

### PARTE G — TRANSACCIONES DISTRIBUIDAS (2PC)

#### Paso 24 — Ver el stock antes del traspaso
```powershell
# Ver el stock del producto 10 en los 9 departamentos
.\demo.ps1 stock 10
```
**Qué hace:** muestra cuántas unidades del producto **10** hay en el almacén de cada departamento.
**Debe aparecer:** 9 filas. **Anota** los números de **SC** y **BE**.

#### Paso 25 — Traspaso normal Santa Cruz → Beni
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

#### Paso 26 — ⭐ Beni se cae a mitad del traspaso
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

### PARTE H — CONCURRENCIA (necesitas 2 terminales)

#### Paso 27 — Dos traspasos al mismo tiempo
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

#### Paso 28 — Comprobar que las cuentas cuadran
```powershell
# Ver el stock del producto 30 en los 9 departamentos
.\demo.ps1 stock 30
```
**Qué hace:** muestra el stock final del producto 30.
**Debe aparecer:** SC bajó **20** (10 + 10), BE subió 10 y CB subió 10.

---

### PARTE I — OPCIONALES (si sobra tiempo o lo piden)

#### Paso 29 — Recuperación de una transacción "en duda" (2 terminales)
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

#### Paso 30 — Escalabilidad: cargar más datos
```powershell
# Cargar 100000 ventas nuevas en Santa Cruz (prueba de escalabilidad)
.\demo.ps1 mas-ventas santacruz 100000
```
**Qué hace:** genera 100.000 ventas nuevas en Santa Cruz.
**Debe aparecer:** se cargan en unos 11 segundos y La Paz ve un total nacional de **150.000**.

---

### AL TERMINAR

#### Paso 31 — Apagar
```powershell
# Apagar los 6 nodos (los datos se conservan); en modo red tambien apaga los de las otras laptops
.\demo.ps1 apagar todos
```
**Qué hace:** apaga los 6 servidores. Los datos se conservan.

---

### Resumen: qué hace cada comando de `demo.ps1`

| Comando | Qué hace |
|---|---|
| `.\demo.ps1 iniciar` | Enciende y configura todo en una sola PC (la primera vez carga los datos) |
| `.\demo.ps1 encender <nodo o todos>` | Enciende nodos: la central todos (también en otras laptops), cada operador solo el suyo |
| `.\demo.ps1 apagar <nodo o todos>` | Apaga nodos con los mismos permisos (los datos se conservan) |
| `.\demo.ps1 panel` / `monitor` | Página web / monitor en PowerShell: qué está conectado y en línea |
| `.\demo.ps1 red-ip` / `red-firewall` / `red-nodo <nodo>` / `red-configurar` | Modo red (Parte 3) |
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

### Extra en modo red: caídas REALES entre laptops

Con las laptops conectadas por VPN, los pasos de caída se pueden hacer de verdad. Deja `.\demo.ps1 monitor` abierto en cada laptop y la página proyectada.

| Qué mostrar | Quién | Qué hacer | Qué se ve |
|---|---|---|---|
| Replicación en vivo | Angelica o Sergio | `.\demo.ps1 catalogo 10 99.90` | En todos los monitores cambia PRECIO P10 |
| Caída real de Beni | Brayan | Desconecta Tailscale | Beni en **rojo PC NO CONECTADA** en todas las pantallas |
| Autonomía local | Brayan (sin red) | `.\demo.ps1 venta beni` | Beni sigue vendiendo en su laptop |
| Consistencia eventual | Sergio | `.\demo.ps1 catalogo 10 5.00`, luego Brayan reconecta Tailscale | Beni recibe el precio y su réplica vuelve a "al dia" |
| Base de datos apagada | Sergio | `.\demo.ps1 apagar beni` y luego `.\demo.ps1 encender beni` | Beni en **ámbar BD APAGADA** y luego verde |
| 2PC entre tres laptops | Sergio | `.\demo.ps1 traspaso SC BE 10 5` | Coordinador, Santa Cruz y Beni en laptops distintas |
| Caída a mitad del 2PC | Sergio + Brayan | `.\demo.ps1 caida-traspaso`; en la pausa Brayan desconecta Tailscale | ROLLBACK automático en Santa Cruz |

### Guion corto de acceso y página web (2 minutos)
1. *"No entra cualquiera."* → `.\demo.ps1 login intruso` → `ACCESO DENEGADO: Usuario no registrado`.
2. *"Cada trabajador tiene un rol."* → `.\demo.ps1 login ana` → `.\demo.ps1 apagar beni` → `PERMISO DENEGADO`.
3. *"La central controla todos los nodos."* → `.\demo.ps1 login sergio` → `.\demo.ps1 apagar beni` → en la página, Beni en ámbar → `.\demo.ps1 encender beni` → verde.
4. *"Todo queda auditado en el nodo central."* → bitácora en la página web.
5. *"La transacción distribuida sigue siendo atómica."* → como `sergio`, traspaso con *Simular caída del destino* → `TRASPASO ABORTADO`.

---

## 8. Problemas frecuentes y comandos de Docker

| Problema | Solución |
|---|---|
| `docker` no se reconoce / `Docker Desktop no esta encendido` | Abre Docker Desktop, espera *Engine running* y abre una PowerShell **nueva** |
| `.\demo.ps1 no se puede cargar ... ejecución de scripts deshabilitada` | Paso 1.4 |
| `Virtual Machine Platform is not enabled` | Paso 1.1 (`wsl --install` como administrador y reiniciar) |
| `port is already allocated` | Tienes PostgreSQL instalado en Windows: detén ese servicio o cambia el puerto en `docker-compose.yml` |
| Una base de datos sale **PC NO CONECTADA** | En esa laptop: Tailscale *Connected*, Docker Desktop abierto, `red-firewall` hecho |
| Una base de datos sale **BD APAGADA** | `.\demo.ps1 encender <nodo>` (la central o su dueño) |
| Probar si se llega a una laptop | `Test-NetConnection 100.101.1.6 -Port 5436` debe decir `TcpTestSucceeded : True` |
| `encender`/`apagar` dice `no responde http://...:8080` | Esa laptop no está en la VPN, tiene Docker cerrado o falta `.\demo.ps1 red-nodo <su nodo>` |
| `red-configurar` dice que un nodo no responde | Revisa su IP en `red.env` y que aparezca en verde |
| La IP de alguien cambió | Corrige `red.env` en **todas** las laptops y vuelvan a empezar (fila siguiente) |
| Empezar de cero en modo red | En cada laptop con nodo: `docker compose down -v` y `.\demo.ps1 red-nodo <nodo>`; luego Sergio: `.\demo.ps1 red-configurar` |
| Volver al modo de una sola PC | `Remove-Item red.env` y `.\demo.ps1 reiniciar` |
| Falló la carga de datos | `docker logs configurador` y luego `.\demo.ps1 reiniciar` |
| La PC va lenta | `.\demo.ps1 apagar todos` cuando no los uses |

```powershell
# ---------------- Revisar ----------------
# Listar los contenedores y su estado: debe decir "Up (healthy)"
docker compose ps
# Ver todos los contenedores, incluso los apagados
docker ps -a
# Ver los ultimos mensajes de un nodo (por ejemplo, Beni)
docker logs --tail 20 nodo6_beni
# Ver cuanta memoria y CPU usa cada nodo (Ctrl + C para salir)
docker stats

# ---------------- Red (simular caidas en una sola PC) ----------------
# Desconectar / reconectar Beni (lo mismo que .\demo.ps1 cortar beni / reconectar beni)
docker network disconnect bolivia_red nodo6_beni
docker network connect bolivia_red nodo6_beni

# ---------------- Borrar (CUIDADO) ----------------
# Quitar los contenedores (los datos se conservan en los volumenes)
docker compose down
# BORRAR los contenedores y TODOS los datos (lo que hace .\demo.ps1 reiniciar)
docker compose down -v
```

### Cómo funciona por dentro
- **`red.env`** dice en qué IP está cada nodo (puerto 5430 + número). Sin `red.env`, todo corre en una sola PC.
- **`demo.ps1`** usa directo los nodos que están en esta laptop; a los demás los contacta por IP y puerto. En una laptop sin nodo enciende un contenedor pequeño (`bolivia_cliente`) solo para consultar.
- **`red-configurar`** ejecuta el mismo `configurar.sh`, pero con las IP: la replicación apunta a la IP de La Paz y `postgres_fdw` a la IP de cada nodo.
- **El panel** (`coordinador/panel.py`, contenedor `bolivia_panel`) consulta los 6 nodos cada 2 s. Lee `pg_stat_user_tables` para la actividad y la gráfica, y `count(*)` para los registros. Con la API de Docker de **su** laptop enciende, apaga o corta **sus** nodos. Por eso, para controlar un nodo de otra laptop, `demo.ps1` le pide la acción al panel de esa laptop.
- **El registro de trabajadores** (`trabajadores`, `accesos`, `verificar_acceso()`) está en La Paz, como un servidor de autenticación. Si La Paz está caída, nadie nuevo puede iniciar sesión, pero quien ya entró sigue trabajando en su nodo (autonomía local).

### Limitaciones (dilo con honestidad si el ingeniero pregunta)
- El control de roles está en la **aplicación** (`demo.ps1` y el panel): quien tenga Docker en la misma PC podría saltárselo con `docker exec`. En producción: un rol de PostgreSQL por trabajador con `GRANT`, `pg_hba.conf` por IP y SSL.
- Todos los nodos usan el usuario `postgres` con la clave de laboratorio `bolivia123`, que viaja dentro de la VPN.
- La página usa HTTP sin cifrar (en producción: HTTPS).
