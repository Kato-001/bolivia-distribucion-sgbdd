# Página web de monitoreo y control de acceso

Este documento explica dos cosas que se agregaron al proyecto:

1. **Control de acceso:** solo los trabajadores registrados pueden usar el sistema. Si alguien no está registrado, `.\demo.ps1 iniciar` no enciende nada.
2. **Página web de monitoreo** (`http://localhost:8080`): muestra en vivo los 6 nodos, quién está conectado a cada uno, y permite **simular caídas** con un botón.

```
   PowerShell (demo.ps1)                Navegador (http://localhost:8080)
          │                                         │
          │  usuario + clave + IPs de la PC          │  usuario + clave
          ▼                                         ▼
   ┌───────────────────────────────────────────────────────────┐
   │  Nodo 1 - La Paz (nodo central)                           │
   │   trabajadores   → quién puede entrar, con qué rol        │
   │   accesos        → bitácora: cada intento y cada acción   │
   │   verificar_acceso() → valida usuario, clave (cifrada) e IP│
   └───────────────────────────────────────────────────────────┘
                                │
          panel web (contenedor bolivia_panel) ──► consulta los 6 nodos cada 2 s
                                └──► API de Docker: cortar red / apagar / encender
```

---

## 1. Usuarios iniciales

Se crean solos al instalar el sistema (`scripts/07_seguridad.sql`). La clave se guarda **cifrada** con `crypt()` + bcrypt (extensión `pgcrypto`), nunca en texto.

| Usuario | Nombre | Rol | Nodo | Clave inicial |
|---|---|---|---|---|
| `admin` | Administrador del sistema | ADMIN | — | `admin123` |
| `sergio` | Estaca Paco Sergio | ADMIN | — | `bolivia2026` |
| `angelica` | Aguilera Malale Angelica Alejandra | OPERADOR | 1 - La Paz | `bolivia2026` |
| `ana` | Añez Moreno Ana Carolina | OPERADOR | 2 - Santa Cruz | `bolivia2026` |
| `daniel` | Candia Garvizu Daniel Esteban | OPERADOR | 3 - Cochabamba | `bolivia2026` |
| `annett` | Cruz Rojas Annett Alejandra | OPERADOR | 4 - Tarija | `bolivia2026` |
| `brayan` | Lopez Rodriguez Brayan | OPERADOR | 5 - Oruro | `bolivia2026` |
| `roberto` | Torrez Escalante Roberto | OPERADOR | 6 - Beni | `bolivia2026` |
| `luis` | Vallejos Aquino Luis Miguel | ANALISTA | — | `bolivia2026` |
| `carlos` | Villagra Siles Carlos Andres | COORDINADOR | — | `bolivia2026` |

> Las claves son de laboratorio. El ADMIN puede cambiarlas desde la página web (sección *Registro de trabajadores* → *Editar*).

## 2. Qué puede hacer cada rol

| Rol | Puede | No puede |
|---|---|---|
| **ADMIN** | Todo: iniciar, reiniciar (borrar), presentación guiada, registrar o dar de baja trabajadores, controlar cualquier nodo | — |
| **OPERADOR** | En **su** nodo: `venta`, `cortar`, `reconectar`, `mas-ventas`, `psql`, `sql` (cualquier sentencia). En los demás nodos: solo `SELECT`/`EXPLAIN`. El de La Paz además cambia precios (`catalogo`) | Traspasos 2PC, tocar nodos ajenos, reiniciar |
| **COORDINADOR** | `traspaso`, `caida-traspaso`, `recuperar`, `stock`, consultas de lectura | Modificar datos de un nodo, cortar nodos |
| **ANALISTA** | `estado`, `monitor`, `stock`, consultas de lectura y ver la bitácora de accesos en la web | Cualquier cambio |
| Todos | `estado`, `monitor`, `stock`, `panel`, `iniciar` (si están registrados y activos) | — |

## 3. Uso desde PowerShell

```powershell
# Encender el sistema: pide usuario y clave. Si no esta registrado, NO entra
.\demo.ps1 iniciar
# Iniciar sesion sin encender nada (si el sistema ya esta encendido); la sesion dura 8 horas
.\demo.ps1 login
# Ver quien tiene la sesion abierta en esta computadora y su rol
.\demo.ps1 quien
# Cerrar la sesion
.\demo.ps1 logout
```

Qué pasa en cada caso:

| Situación | Resultado |
|---|---|
| Usuario que no existe | `ACCESO DENEGADO: Usuario no registrado` y, si La Paz estaba apagada, se vuelve a apagar |
| Clave incorrecta | `ACCESO DENEGADO: Clave incorrecta` |
| Trabajador dado de baja | `ACCESO DENEGADO: Usuario dado de baja` |
| Trabajador con IP fija entrando desde otra PC | `ACCESO DENEGADO: Computadora no autorizada (IP permitida: ...)` |
| Comando sin sesión | `No hay una sesion abierta...` |
| Comando que su rol no permite | `PERMISO DENEGADO para daniel (rol OPERADOR): ...` |

**Todos** estos intentos quedan en la tabla `accesos` de La Paz, con fecha, usuario, IP, computadora, acción y motivo:

```powershell
# Ver los ultimos 15 accesos (permitidos y denegados) guardados en La Paz
.\demo.ps1 sql lapaz "SELECT fecha_hora, usuario, ip, accion, resultado, motivo FROM accesos ORDER BY id_acceso DESC LIMIT 15;"
```

### Registro por IP: "cada IP es una computadora de un trabajador"

Cada trabajador puede tener una **IP permitida** (columna `ip_permitida`). Si la tiene, solo puede entrar desde la computadora que tenga esa IP; si está vacía, puede entrar desde cualquiera. En el modo red se usa la IP de la VPN (Tailscale `100.x` o Radmin `26.x`), que es fija para cada laptop.

```powershell
# (ADMIN) Fijar la computadora desde la que Roberto puede entrar (la IP de SU laptop en la VPN)
.\demo.ps1 sql lapaz "UPDATE trabajadores SET ip_permitida = '100.64.0.6' WHERE usuario = 'roberto';"
```

También se puede hacer desde la página web (*Registro de trabajadores* → *Editar* → *IP permitida*).

## 4. La página web

```powershell
# Encender el panel web y abrirlo en el navegador
.\demo.ps1 panel
```

Se abre `http://localhost:8080`. Pide usuario y clave (los mismos de la tabla). Lo que muestra:

| Sección | Qué se ve |
|---|---|
| **Encabezado** | Cuántas bases de datos están activas (`6/6` en verde, `5/6` en rojo) y quién entró |
| **Mapa de las bases de datos** | Mapa de Bolivia con cada base de datos en su ciudad: punto verde **ACTIVA** (con pulso) o rojo **INACTIVA**. Las líneas la unen con La Paz (verde = enlace activo, roja punteada = caído). Los puntos grises son los departamentos que atiende otra ciudad (Sucre → Tarija, Potosí → Oruro, Cobija → Beni) |
| **Operaciones por segundo (en vivo)** | Gráfica de líneas de los últimos 3 minutos, una línea por base de datos: filas insertadas, modificadas o borradas por segundo. Si una base de datos se cae, su línea se corta |
| **Registros por base de datos** | Gráfica de barras con el total de registros de cada base de datos |
| **Bases de datos** | Una tarjeta por base de datos: ACTIVA / INACTIVA, responsable, **registros de cada tabla** (ventas, detalle, inventario, clientes, productos, traspasos...) con su total, y los botones de simulación |
| **Actividad en vivo** | Cada modificación en cualquier base de datos (hecha desde la página, PowerShell, VS Code, pgAdmin o DBeaver), las últimas ventas del país y los eventos del sistema (`BD Beni: ACTIVA -> RED CORTADA`, quién cortó qué) |
| **Conexiones activas** | Quién está conectado a cada nodo: replicación del catálogo, consultas FDW de La Paz, coordinador 2PC y **trabajadores** (`daniel@192.168.0.16`) |
| **Transacción 2PC** | Formulario de traspaso (normal o *simular caída del destino*) con la salida del coordinador en vivo, y botón *Recuperar 2PC pendientes* |
| **Registro de trabajadores** (ADMIN) | Alta, edición, cambio de clave, IP permitida, dar de baja / reactivar |
| **Bitácora de accesos** (ADMIN y ANALISTA) | Los últimos 25 accesos y acciones |

### Estados de una base de datos

Cada tarjeta muestra dos cosas por separado: la **computadora** (CONECTADA / NO CONECTADA) y la **base de datos** (ENCENDIDA / APAGADA).

| Estado | Qué significa | Cómo se produce |
|---|---|---|
| **ACTIVA** (verde) | Computadora conectada y base de datos respondiendo | Normal |
| **BD APAGADA** (ámbar) | La computadora contesta, pero PostgreSQL no está encendido | Botón *Apagar*, o en modo red el compañero aún no ejecutó `red-nodo` |
| **PC NO CONECTADA** (rojo) | No se llega a la computadora | En modo red: el compañero no está en la VPN o tiene Docker cerrado. En una sola PC: botón *Cortar red* |

¿Cómo sabe la página si la computadora está conectada? Si la base de datos no responde, prueba el puerto: si la computadora **rechaza** la conexión, está encendida y conectada, pero sin PostgreSQL (**BD APAGADA**). Si no hay respuesta, hace **ping**. Si tampoco contesta, la computadora **no está conectada**. Por eso `red-firewall` también permite el ping.

### Simular una caída desde la página

1. Entra como `roberto` (operador de Beni) o como `sergio` (ADMIN).
2. En la tarjeta **BD Beni**, presiona **Cortar red**.
3. En unos 2 segundos: la tarjeta dice `INACTIVA` (sin conexión de red), Beni se pone rojo en el mapa y su línea con La Paz se vuelve roja punteada, su línea de la gráfica se corta, el encabezado dice `5/6 bases de datos activas` y aparece el evento.
4. En **Conexiones activas**, La Paz deja de mostrar `Enviando catalogo a sub_catalogo_nodo6_beni`.
5. Presiona **Reconectar**: todo vuelve a verde y Beni recibe los cambios del catálogo que se perdió.

**Apagar** es una caída más fuerte: el servidor se detiene. Al **Encender**, PostgreSQL arranca de nuevo y recupera sus datos y las transacciones preparadas desde el disco (WAL).

> Si `daniel` intenta cortar Beni, la página responde `Su rol (OPERADOR) no puede controlar nodo6_beni` y queda registrado como DENEGADO.

### Traspaso 2PC con caída desde la página

1. Entra como `carlos` (COORDINADOR) o un ADMIN.
2. Origen `SC`, destino `BE`, producto `10`, cantidad `5`, modo **Simular caída del destino**.
3. Presiona **Ejecutar traspaso**. En la consola se ve: las dos operaciones bloqueadas, la pausa, `>>> SIMULACION: se corto la red de nodo6_beni`, Santa Cruz vota SÍ, Beni no responde, `ROLLBACK PREPARED ejecutado en Nodo 2 - Santa Cruz` y `TRASPASO ABORTADO`.
4. Al terminar, el panel reconecta Beni solo. El stock de Santa Cruz no cambió.

## 5. Guion de 2 minutos para la presentación

1. *"Nuestro sistema no deja entrar a cualquiera."* → `.\demo.ps1 login intruso` con cualquier clave → `ACCESO DENEGADO: Usuario no registrado`.
2. *"Cada trabajador tiene un rol."* → `.\demo.ps1 login daniel` → `.\demo.ps1 cortar beni` → `PERMISO DENEGADO`.
3. *"Todo queda auditado en el nodo central."* → mostrar la bitácora en la página web.
4. *"Monitoreamos las bases de datos en vivo."* → en la página, como `roberto`, **Cortar red** de Beni → en el mapa pasa a INACTIVA y su línea de la gráfica se corta → **Reconectar**.
5. *"Y la transacción distribuida sigue siendo atómica."* → como `carlos`, traspaso con *Simular caída del destino* → `TRASPASO ABORTADO`.
6. Volver a entrar como `sergio` para continuar con la presentación.

## 6. Cómo funciona por dentro

| Pieza | Dónde | Qué hace |
|---|---|---|
| Tablas `trabajadores` y `accesos` | `scripts/07_seguridad.sql` (solo La Paz) | El registro y la bitácora. `CHECK` en el rol; un OPERADOR debe tener nodo |
| `verificar_acceso(usuario, clave, ips[], equipo, accion)` | Función PL/pgSQL en La Paz | Comprueba que exista, esté activo, la clave (`crypt`) y la IP. Siempre escribe en `accesos` |
| `registrar_evento(...)` | Función SQL en La Paz | Guarda en `accesos` las acciones importantes (cortar, traspaso, venta...) |
| Sesión de PowerShell | Archivo `.sesion` (no se sube a GitHub) | Guarda usuario, rol, nodo e IP durante 8 horas |
| Puerta de entrada | `demo.ps1`, antes del `switch` | Antes de cada comando revisa la sesión y el rol |
| `application_name` | `PGAPPNAME=usuario@ip` en cada `psql` | Así `pg_stat_activity` y la página muestran **qué trabajador** está conectado |
| Panel web | `coordinador/panel.py` + `panel.html`, contenedor `bolivia_panel` | Servidor HTTP de Python. Cada 2 s consulta los 6 nodos en paralelo (timeout de 2 s) |
| Actividad en vivo y gráfica de operaciones | `pg_stat_user_tables` | Cada 2 s lee cuántas filas se insertaron, modificaron o borraron en cada tabla; si el número cambió, alguien modificó esa tabla. La diferencia dividida entre los segundos transcurridos es el valor de la gráfica |
| Registros | `count(*)` de cada tabla | Conteo exacto en cada base de datos cada 2 s (tarda unos 10 ms) |
| Simulación de caídas | API de Docker (`/var/run/docker.sock`) | `POST /networks/bolivia_red/disconnect` (cortar), `/connect` (reconectar), `/containers/<nodo>/stop` y `/start` |

¿Por qué el registro está en **La Paz**? Porque es el nodo central (como un servidor de autenticación de una empresa). Consecuencia realista: **si La Paz está caída, nadie nuevo puede iniciar sesión**, pero quien ya entró sigue trabajando en su nodo (autonomía local).

## 7. En el modo red (varias laptops)

- Cada laptop puede abrir su propio panel con `.\demo.ps1 panel`: el panel usa `red.env` para llegar por IP a los nodos de las otras laptops, así que **todos ven los 6 nodos**.
- Los botones *Cortar / Apagar* solo funcionan para los nodos que corren **en esa laptop** (Docker de una PC no controla la de otra). Los demás aparecen con ubicación *otra computadora*.
- Cuando un compañero desconecta su WiFi o VPN, su nodo aparece **CAIDO** en todos los paneles: es una caída real.
- `.\demo.ps1 red-nodo beni` también pide usuario y clave: solo puede encender Beni su operador (`roberto`) o un ADMIN. La laptop de La Paz debe encenderse **primero**, porque ahí está el registro.
- Los demás pueden ver el panel de otra laptop entrando a `http://<IP-de-esa-laptop>:8080` (si el firewall permite el puerto 8080).

## 8. Limitaciones (dilo con honestidad si el ingeniero pregunta)

- El control de `demo.ps1` es una **capa de aplicación**: quien tenga Docker en la misma PC podría saltárselo con `docker exec` directo. En producción la protección real se hace en PostgreSQL: un **rol de base de datos por trabajador** con `GRANT` solo sobre sus tablas, `pg_hba.conf` que acepte solo ciertas IPs y conexiones con SSL.
- Todos los nodos usan el usuario `postgres` con la misma clave de laboratorio (`bolivia123`).
- La página web usa HTTP sin cifrar (en producción: HTTPS).
- La sesión de PowerShell es un archivo local; no está firmada.

## 9. Preguntas que pueden hacer sobre esto

**¿Dónde se guardan las claves y cómo?**
> En la tabla `trabajadores` de La Paz, columna `clave_hash`, cifradas con `crypt(clave, gen_salt('bf'))` (bcrypt, extensión `pgcrypto`). Para validar se compara `crypt(clave_escrita, clave_hash) = clave_hash`. La clave original nunca se guarda.

**¿Qué pasa si alguien no registrado ejecuta `.\demo.ps1 iniciar`?**
> El script enciende solo La Paz, llama a `verificar_acceso()`, recibe `DENEGADO`, registra el intento en `accesos` y vuelve a apagar La Paz. Los otros 5 nodos nunca se encienden.

**¿Cómo saben qué trabajador está conectado a un nodo?**
> Cada conexión de `demo.ps1` lleva `application_name = usuario@ip`. PostgreSQL lo muestra en `pg_stat_activity`, y la página web lo lee de ahí junto con la IP de origen (`client_addr`) y el tipo de proceso (`walsender` = replicación, `postgres_fdw` = consulta distribuida, `coordinador_2pc`).

**¿Cómo detecta la página que un nodo se cayó?**
> Cada 2 segundos intenta conectarse a los 6 nodos en paralelo, con un tiempo máximo de 2 segundos. Si responde: EN LÍNEA. Si no, mira en Docker si el contenedor está detenido (APAGADO) o fuera de la red (RED CORTADA); si no puede saberlo (otra laptop), CAÍDO.

**¿Cómo simula la página una caída?**
> Con la API de Docker: desconecta el contenedor de la red `bolivia_red` (como desenchufar el cable de red) o lo detiene (como apagar el servidor). No es un dibujo: el nodo deja de responder de verdad, y la replicación, las consultas FDW y el 2PC reaccionan igual que en una caída real.

**¿Esto es seguridad de base de datos distribuida?**
> Es **autenticación y autorización centralizadas** con **auditoría**: un único registro (en el nodo central) decide quién entra a cualquier nodo, y todas las acciones quedan trazadas. La limitación es que se aplica en la herramienta y no en el motor; el siguiente paso sería crear un rol de PostgreSQL por trabajador y restringir `pg_hba.conf`.
