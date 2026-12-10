# Defensa por integrante — BoliviaDistribución

Cada integrante tiene **un área del proyecto** de la que es responsable. Para cada área hay:

- **Aporte:** lo que esa persona trabajó (dilo así en la defensa).
- **Archivos:** dónde está su parte, por si el ingeniero pide verlo.
- **Demostración:** los comandos que esa persona ejecuta en vivo, con comentarios.
- **Preguntas:** de 8 a 10 preguntas propias de su área, con la respuesta.

> **Muy importante:** cada uno debe **ejecutar su demostración al menos 2 veces antes de la defensa** y leer sus archivos. El ingeniero puede pedir "muéstrame dónde está eso en el código" o "ejecútalo otra vez cambiando un valor". Si lo practicaste, lo vas a poder hacer con tranquilidad.

**Cómo está armado para la defensa (modo red):** cada integrante maneja **su nodo en su laptop**, conectados por Tailscale. Cada área de abajo corresponde al **nodo que maneja esa persona**, así sus comandos se ejecutan en su propia laptop:

| Integrante | Nodo que maneja | Dónde corre | Área que defiende |
|---|---|---|---|
| Estaca Paco Sergio | 1 La Paz (central) + panel | Su laptop | Arquitectura, Docker, red y central (ADMIN) |
| Villagra Siles Carlos Andres | 2 Santa Cruz | Su laptop | Fragmentación horizontal y escalabilidad |
| Vallejos Aquino Luis Miguel | 3 Cochabamba | Laptop de Sergio (Luis lo maneja por la VPN) | Carga de datos y operaciones locales |
| Torrez Escalante Roberto | 4 Tarija y Chuquisaca | Su laptop | Fragmentación derivada, mixta y JOIN distribuido |
| Aguilera Malale Angelica Alejandra | 5 Oruro y Potosí | Su laptop | Replicación y consistencia eventual |
| Lopez Rodriguez Brayan | 6 Beni y Pando | Su laptop (**Linux**) | Caídas y autonomía local |
| Añez Moreno Ana Carolina | (consulta La Paz por la VPN) | — | Nodo central: catálogo maestro y datos financieros |
| Candia Garvizu Daniel Esteban | (consulta La Paz por la VPN) | — | Transparencia y optimización de consultas |
| Cruz Rojas Annett Alejandra | (Sergio ejecuta el 2PC) | — | Coordinador 2PC, recuperación y concurrencia |

**Antes de practicar:** Docker Desktop y Tailscale encendidos, y `.\demo.ps1 login` con tu usuario (tu nombre en minúsculas, clave `bolivia2026`). Con tu usuario **modificas solo tu nodo**; en los demás solo puedes consultar.

> **En modo red NADIE ejecuta `.\demo.ps1 reiniciar` ni `docker compose down -v`:** borran los 50.000 datos de su nodo y hay que volver a configurar todo. Para apagar y prender se usa `.\demo.ps1 apagar <nodo>` y `.\demo.ps1 encender <nodo>`.

---

## Conexión en red: usuario, clave y pruebas de cada integrante

Cuando un comando pide **Usuario** y **Clave**, se escribe el **usuario de trabajador** de la tabla de abajo (su nombre en minúsculas) y la clave **`bolivia2026`**. La clave no se ve mientras se escribe: es normal, se escribe y se presiona Enter. Ese usuario lo verifica La Paz (laptop de Sergio), así que **la laptop de Sergio y su Tailscale tienen que estar encendidos**.

> No es la clave de PostgreSQL (`bolivia123`): esa la usa el sistema por dentro. Son claves de laboratorio, las mismas del registro inicial (`scripts/07_seguridad.sql`).

| Integrante | Usuario | Clave | Rol | Nodo que maneja en red | Encender su nodo (la primera vez) |
|---|---|---|---|---|---|
| Estaca Paco Sergio | `sergio` | `bolivia2026` | **ADMIN (central)** | 1 La Paz (+ los que falten) | `.\demo.ps1 red-nodo lapaz cochabamba` |
| Villagra Siles Carlos Andres | `carlos` | `bolivia2026` | OPERADOR | 2 Santa Cruz | `.\demo.ps1 red-nodo santacruz` |
| Torrez Escalante Roberto | `roberto` | `bolivia2026` | OPERADOR | 4 Tarija y Chuquisaca | `.\demo.ps1 red-nodo tarija` |
| Aguilera Malale Angelica Alejandra | `angelica` | `bolivia2026` | OPERADOR | 5 Oruro y Potosí | `.\demo.ps1 red-nodo oruro` |
| Lopez Rodriguez Brayan | `brayan` | `bolivia2026` | OPERADOR | 6 Beni y Pando | `.\demo.ps1 red-nodo beni` (en Linux: `docker compose up -d nodo6_beni`) |
| Añez Moreno Ana Carolina | `ana` | `bolivia2026` | OPERADOR | 2 Santa Cruz (cuando se conecte) | — |
| Candia Garvizu Daniel Esteban | `daniel` | `bolivia2026` | OPERADOR | 3 Cochabamba (cuando se conecte) | `.\demo.ps1 red-nodo cochabamba` |
| Cruz Rojas Annett Alejandra | `annett` | `bolivia2026` | OPERADOR | 4 Tarija (comparte con Roberto) | — |
| Vallejos Aquino Luis Miguel | `luis` | `bolivia2026` | OPERADOR | 3 Cochabamba (corre en la laptop de Sergio; Luis lo maneja por la VPN) | No hace falta: `.\demo.ps1 encender cochabamba` |

> El **nodo en red** es la laptop donde corre cada base de datos. El **área** de cada uno (más abajo) es el tema que explica en la defensa; pueden no coincidir.

### Orden para que todo funcione

1. **Sergio** enciende primero: Docker Desktop abierto, Tailscale *Connected*, `.\demo.ps1 red-nodo lapaz cochabamba` y `.\demo.ps1 panel`.
2. **Cada compañero**: Docker Desktop abierto, Tailscale *Connected*, `git pull`, **crear `red.env`** (abajo), **`.\demo.ps1 red-verificar`** hasta que diga *TODO LISTO*, y su comando de la tabla (la primera vez). La página de Sergio lo pone en 🟢.
3. **Sergio**, cuando las bases de datos estén en verde, **una sola vez**: `.\demo.ps1 red-configurar` → **SISTEMA DISTRIBUIDO LISTO**.
4. **Los días siguientes** ya no hace falta `red-nodo`: Sergio enciende todo con `.\demo.ps1 encender todos`, o cada uno el suyo con `.\demo.ps1 encender <su nodo>`.

### Crear `red.env` (copiar y pegar, una sola vez)

`red.env` **no viene con `git pull`** (no se sube a GitHub porque tiene las IP del grupo). Por eso a Brayan le funcionaba y a los demás les salía que falta: cada uno tiene que crearlo. El nombre debe ser **exactamente `red.env`**: no `nodo.env`, ni `red.env.txt`, ni `red (1).env`.

**Windows:** abrir PowerShell **dentro de la carpeta del proyecto** y pegar todo este bloque de una vez:
```powershell
# Crea el archivo red.env del grupo en la carpeta del proyecto
@"
NODO1_HOST=100.92.35.125    # Nodo 1 - La Paz (central)  | Estaca Paco Sergio
NODO2_HOST=100.83.45.102    # Nodo 2 - Santa Cruz         | Villagra Siles Carlos Andres
NODO3_HOST=100.92.35.125    # Nodo 3 - Cochabamba         | Estaca Paco Sergio
NODO4_HOST=100.70.27.46     # Nodo 4 - Tarija y Chuquisaca | Torrez Escalante Roberto
NODO5_HOST=100.75.181.94    # Nodo 5 - Oruro y Potosi      | Aguilera Malale Angelica Alejandra
NODO6_HOST=100.105.73.7     # Nodo 6 - Beni y Pando        | Lopez Rodriguez Brayan
"@ | Set-Content red.env -Encoding UTF8
# Comprobar que quedo bien (deben salir las 6 lineas)
Get-Content red.env
```

**Linux (Brayan):** en la carpeta del proyecto:
```bash
cat > red.env <<'FIN'
NODO1_HOST=100.92.35.125    # Nodo 1 - La Paz (central)  | Estaca Paco Sergio
NODO2_HOST=100.83.45.102    # Nodo 2 - Santa Cruz         | Villagra Siles Carlos Andres
NODO3_HOST=100.92.35.125    # Nodo 3 - Cochabamba         | Estaca Paco Sergio
NODO4_HOST=100.70.27.46     # Nodo 4 - Tarija y Chuquisaca | Torrez Escalante Roberto
NODO5_HOST=100.75.181.94    # Nodo 5 - Oruro y Potosi      | Aguilera Malale Angelica Alejandra
NODO6_HOST=100.105.73.7     # Nodo 6 - Beni y Pando        | Lopez Rodriguez Brayan
FIN
```

> Si alguien cambia de laptop o se une un compañero nuevo, Sergio actualiza estas líneas aquí y todos vuelven a pegar el bloque.

### Verificar antes de empezar (para que no dé error)

Cada uno, en su laptop, dentro de la carpeta del proyecto:
```powershell
# Revisa todo lo necesario y dice que falta y como arreglarlo
.\demo.ps1 red-verificar
```
Debe terminar con **`TODO LISTO en esta computadora.`** Si sale `[FALTA]`, se arregla lo que dice la flecha `->`, **de arriba hacia abajo**, y se vuelve a ejecutar.

| Lo que revisa | Si falta | Cómo se arregla |
|---|---|---|
| Docker Desktop encendido | `Docker Desktop no esta encendido` | Abrir Docker Desktop y esperar *Engine running* |
| `red.env` en la carpeta | `[FALTA] Archivo red.env` | Pegar el bloque de arriba (*Crear red.env*) |
| Tailscale conectado | `[FALTA] Tailscale conectado` | Abrir Tailscale; si no está en la red del grupo: `tailscale up --auth-key=...` |
| Llega a La Paz | `[FALTA] Esta computadora llega a La Paz` | Sergio con La Paz encendida y Tailscale *Connected* en las dos laptops |
| Docker llega a La Paz | `[FALTA] Docker ... llega a La Paz` | Reiniciar Docker Desktop (clic derecho en la ballena → **Restart**) |
| Sin nodos de prueba | `[FALTA] Sin nodos de prueba` | `docker compose down -v` (borra la prueba de una sola PC) |
| Firewall | `[FALTA] Firewall abierto` | PowerShell **como administrador**: `.\demo.ps1 red-firewall` |
| PostgreSQL de Windows | `[FALTA] Sin PostgreSQL de Windows` | Servicios de Windows → `postgresql-x64-...` → **Detener** (Tipo de inicio: Manual) |
| Su nodo encendido | `[FALTA] Nodo ... encendido` | La primera vez `.\demo.ps1 red-nodo <su nodo>`; después `.\demo.ps1 encender <su nodo>` |

### Lista de cada integrante (en orden)

| Integrante | 1. Crear `red.env` | 2. Verificar | 3. Encender (1.ª vez) | 4. Usuario / clave | 5. Primera prueba |
|---|---|---|---|---|---|
| Estaca Paco Sergio | Ya lo tiene | `.\demo.ps1 red-verificar` | `.\demo.ps1 red-nodo lapaz cochabamba` y `.\demo.ps1 panel` | `sergio` / `bolivia2026` | `.\demo.ps1 sql lapaz "SELECT count(*) FROM trabajadores;"` |
| Villagra Siles Carlos Andres | Bloque de arriba | `.\demo.ps1 red-verificar` | `.\demo.ps1 red-nodo santacruz` | `carlos` / `bolivia2026` | `.\demo.ps1 sql santacruz "SELECT count(*) FROM ventas;"` |
| Torrez Escalante Roberto | Bloque de arriba | `.\demo.ps1 red-verificar` | `.\demo.ps1 red-nodo tarija` | `roberto` / `bolivia2026` | `.\demo.ps1 sql tarija "SELECT count(*) FROM ventas;"` |
| Aguilera Malale Angelica Alejandra | Bloque de arriba | `.\demo.ps1 red-verificar` | `.\demo.ps1 red-nodo oruro` | `angelica` / `bolivia2026` | `.\demo.ps1 sql oruro "SELECT count(*) FROM ventas;"` |
| Lopez Rodriguez Brayan (Linux) | Bloque de Linux | `docker ps` (debe salir solo `nodo6_beni` y `bolivia_panel`) | `docker compose up -d nodo6_beni` y `NODO1_HOST=100.92.35.125 NODO1_PORT=5431 docker compose up -d panel` | `brayan` / `bolivia2026` | `docker exec nodo6_beni psql -U postgres -d bolivia -c "SELECT count(*) FROM ventas;"` |
| Vallejos Aquino Luis Miguel | Bloque de arriba | `.\demo.ps1 red-verificar` (sale que no tiene nodos en su laptop: es normal) | No hace falta: Cochabamba corre en la laptop de Sergio | `luis` / `bolivia2026` | `.\demo.ps1 sql cochabamba "SELECT count(*) FROM ventas;"` |

> Los datos ya están cargados (Sergio ejecutó `red-configurar`): La Paz 11.000 ventas, Santa Cruz 15.000, Cochabamba 10.000, Tarija 6.000, Oruro 5.000 y Beni 3.000, en total **50.000**.

### Primeras pruebas (cada uno en su laptop, con su nodo)

El ejemplo es de **Roberto (Tarija)**. Cada uno cambia `tarija` por **su** nodo (`santacruz`, `oruro`, `beni`...) y `TJ` por su departamento (`SC`, `OR`, `BE`...).

```powershell
# 1) Iniciar sesion con su usuario (pide Usuario y Clave: roberto / bolivia2026); dura 8 horas
.\demo.ps1 login
# Ver con que usuario y rol esta
.\demo.ps1 quien

# 2) VER lo que tiene su base de datos
# Contar las ventas de su nodo
.\demo.ps1 sql tarija "SELECT count(*) AS ventas FROM ventas;"
# Ventas por departamento (solo aparecen los de su nodo: fragmentacion horizontal)
.\demo.ps1 sql tarija "SELECT departamento_id, count(*), sum(total_bs) FROM ventas GROUP BY 1;"
# Las 5 ventas mas recientes
.\demo.ps1 sql tarija "SELECT id_venta, fecha_hora, departamento_id, total_bs FROM ventas ORDER BY fecha_hora DESC LIMIT 5;"
# Stock del producto 10 en su almacen
.\demo.ps1 sql tarija "SELECT a.departamento_id, i.id_producto, i.stock_actual FROM inventario i JOIN almacenes a USING (id_almacen) WHERE i.id_producto = 10;"

# 3) MODIFICAR su base de datos (permitido: es SU nodo)
# Registrar una venta nueva (descuenta inventario); en la pagina de Sergio aparece al instante
.\demo.ps1 venta tarija
# Subir el stock del producto 10 en su almacen
.\demo.ps1 sql tarija "UPDATE inventario SET stock_actual = stock_actual + 5 WHERE id_producto = 10 RETURNING id_almacen, stock_actual;"
# Cambiar el telefono de un cliente de su nodo
.\demo.ps1 sql tarija "UPDATE clientes_datos_generales SET telefono = '70000000' WHERE id_cliente = (SELECT min(id_cliente) FROM clientes_datos_generales) RETURNING id_cliente, razon_social, telefono;"

# 4) Las REGLAS del sistema se cumplen aunque sea su nodo
# Guardar una venta de La Paz en su nodo (DEBE dar error: fragmentacion, CHECK)
.\demo.ps1 sql tarija "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',10000001,1);"
# Cambiar un precio en su copia del catalogo (DEBE dar error: replica de solo lectura)
.\demo.ps1 sql tarija "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;"
```

**Brayan (Linux, Beni):** en Linux no hay `demo.ps1`; usa `docker exec` directo sobre su nodo (`nodo6_beni`), en la terminal y dentro de la carpeta del proyecto:

```bash
# Alias para escribir menos (vale mientras la terminal este abierta)
alias beni='docker exec -i nodo6_beni psql -U postgres -d bolivia -c'

# VER su base de datos
beni "SELECT count(*) AS ventas FROM ventas;"
beni "SELECT departamento_id, count(*), sum(total_bs) FROM ventas GROUP BY 1;"
beni "SELECT id_venta, fecha_hora, departamento_id, total_bs FROM ventas ORDER BY fecha_hora DESC LIMIT 5;"

# MODIFICAR su base de datos: una venta nueva (descuenta inventario)
beni "SELECT registrar_venta((SELECT id_cliente FROM clientes_datos_generales ORDER BY random() LIMIT 1), (1 + floor(random()*200))::int, 1) AS id_venta_nueva;"
beni "UPDATE inventario SET stock_actual = stock_actual + 5 WHERE id_producto = 10 RETURNING id_almacen, stock_actual;"

# REGLAS (DEBEN dar error): venta de La Paz en Beni y cambiar precio en la replica
beni "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',60000001,1);"
beni "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;"

# Apagar y encender su nodo (en la pagina pasa a ambar y vuelve a verde)
docker compose stop nodo6_beni
docker compose start nodo6_beni
```

> Con `docker exec` Brayan entra como `postgres` a **su** nodo: ahí no hay control por usuario (eso lo hace `demo.ps1`). Las reglas de la base (CHECK de fragmentación y réplica de solo lectura) sí se cumplen igual. Si instala PowerShell en Linux (`sudo snap install powershell --classic`), puede usar `pwsh ./demo.ps1` como los demás.

### Pruebas en el nodo de OTRO (solo puede ver, no modificar)

```powershell
# Consultar el nodo de otro: PERMITIDO (solo lectura)
.\demo.ps1 sql beni "SELECT count(*) FROM ventas;"
# Modificar el nodo de otro: PERMISO DENEGADO (queda registrado en La Paz)
.\demo.ps1 sql beni "UPDATE inventario SET stock_actual = 0 WHERE id_producto = 10;"
# Registrar una venta en el nodo de otro: PERMISO DENEGADO
.\demo.ps1 venta beni
# Apagar el nodo de otro: PERMISO DENEGADO
.\demo.ps1 apagar beni
```

> El ejemplo usa `beni` como nodo ajeno. **Brayan** no puede hacer estas pruebas con `docker exec` (entraría como `postgres`); se las muestra otro compañero usando `beni`, o él usa `pwsh ./demo.ps1` con `tarija`.

### Encender y apagar (su nodo; Sergio, todos)

```powershell
# Cada uno: apagar SU nodo -> en la pagina pasa a ambar (BD APAGADA)
.\demo.ps1 apagar tarija
# Con el nodo apagado, su consulta DEBE mostrar "SERVIDOR CAIDO" (no hay base de datos)
.\demo.ps1 sql tarija "SELECT count(*) FROM ventas;"
# Encenderlo otra vez -> en la pagina vuelve a verde y la consulta funciona
.\demo.ps1 encender tarija

# Solo Sergio (central): apagar o encender el nodo de cualquiera, o todos
.\demo.ps1 apagar tarija
.\demo.ps1 encender todos
```

### Pruebas de caída (con todo el grupo conectado)

| # | Quién | Qué hace | Qué debe verse |
|---|---|---|---|
| 1 | Sergio | `.\demo.ps1 sql lapaz "SELECT nodo_origen, count(*) FROM ventas_nacionales GROUP BY 1 ORDER BY 1;"` | Las ventas de todas las laptops con **una sola consulta** |
| 2 | Brayan | `sudo tailscale down` | Beni en 🔴 **PC NO CONECTADA** en la página |
| 3 | Brayan (sin red) | `docker exec nodo6_beni psql -U postgres -d bolivia -c "SELECT count(*) FROM ventas;"` | Su nodo sigue funcionando (**autonomía local**) |
| 4 | Sergio | `.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales_disponibles();"` | Aviso *Beni no disponible* y el total de los demás |
| 5 | Sergio | `.\demo.ps1 catalogo 10 99.90` | Los nodos conectados reciben el precio; Beni no |
| 6 | Brayan | `sudo tailscale up` | Beni en 🟢 y recibe el precio que se perdió (**consistencia eventual**) |
| 7 | Sergio | `.\demo.ps1 apagar santacruz` | Santa Cruz en 🟠; Carlos consulta su nodo y le da error |
| 8 | Sergio | `.\demo.ps1 encender santacruz` | Santa Cruz en 🟢; a Carlos le vuelve a funcionar |
| 9 | Sergio | `.\demo.ps1 traspaso SC BE 10 5` | Traspaso 2PC entre la laptop de Carlos y la de Brayan |
| 10 | Sergio + Brayan | `.\demo.ps1 caida-traspaso`; en la pausa Brayan ejecuta `sudo tailscale down` | **ROLLBACK** automático en Santa Cruz (después Brayan: `sudo tailscale up`) |
| 11 | Sergio | `.\demo.ps1 sql lapaz "SELECT fecha_hora, usuario, accion, resultado FROM accesos ORDER BY id_acceso DESC LIMIT 15;"` | La bitácora con todo lo que hizo cada uno, incluidos los PERMISO DENEGADO |

> Las restricciones por usuario se cumplen usando `demo.ps1`. Si alguien entra directo con VS Code (SQLTools), pgAdmin o DBeaver, usa el usuario `postgres` y ahí no hay control por integrante. Para las pruebas usen siempre `demo.ps1`.


---

## Reparto de áreas

Cada área corresponde al **nodo que maneja esa persona en red**, así cada uno demuestra su parte en su propia laptop.

| # | Integrante | Nodo en red | Área | Pruebas de la guía |
|---|---|---|---|---|
| 1 | Estaca Paco Sergio | 1 La Paz (central) | Coordinación, arquitectura, Docker y red | 1 |
| 2 | Villagra Siles Carlos Andres | 2 Santa Cruz | Fragmentación horizontal de VENTAS y escalabilidad | 2, 13 |
| 3 | Vallejos Aquino Luis Miguel | 3 Cochabamba | Carga de datos y operaciones locales | — (demostración propia) |
| 4 | Torrez Escalante Roberto | 4 Tarija y Chuquisaca | Fragmentación derivada, mixta y JOIN distribuido | 6 |
| 5 | Aguilera Malale Angelica Alejandra | 5 Oruro y Potosí | Replicación y consistencia eventual | 8 |
| 6 | Lopez Rodriguez Brayan | 6 Beni y Pando (Linux) | Caídas, autonomía local y participante del 2PC | 7, 10 |
| 7 | Añez Moreno Ana Carolina | — (consulta La Paz) | Nodo central: catálogo maestro y datos financieros | 3, 4 |
| 8 | Candia Garvizu Daniel Esteban | — (consulta La Paz) | Transparencia y optimización de consultas | 5, 5B |
| 9 | Cruz Rojas Annett Alejandra | — (Sergio ejecuta) | Coordinador 2PC, recuperación y concurrencia | 9, 11, 12 |

**Orden sugerido para exponer** (sigue el recorrido de un dato): 1 → 7 → 2 → 3 → 4 → 5 → 8 → 6 → 9. Primero la infraestructura y la central, luego los datos y su distribución por nodo, después las consultas y al final las fallas y transacciones.

> El reparto se puede cambiar: si alguien domina más otro tema, intercambien secciones completas.

---

## 1. Estaca Paco Sergio — Coordinación, arquitectura, Docker y red (nodo central)

### Aporte
Diseñó la **arquitectura general** de 6 nodos y la montó en **Docker**. Escribió el `docker-compose.yml` con los 6 servidores PostgreSQL, la red `bolivia_red`, los volúmenes de datos y los parámetros que necesita el sistema (replicación lógica, 2PC y detección de caídas). También armó el **configurador automático**, que deja todo listo con un solo comando, y la herramienta `demo.ps1` que usa el grupo para las pruebas. Para la defensa armó el **modo red**: cada nodo corre en la laptop de un integrante y se conectan por una VPN (Tailscale). Su laptop es la **central**: tiene La Paz, Cochabamba y el panel web, y como ADMIN puede encender y apagar cualquier nodo.

### Archivos
`docker-compose.yml`, `scripts/00_init_nodo.sh`, `scripts/configurar.sh`, `demo.ps1`, `red.env`, `coordinador/panel.py`

### Demostración
```powershell
# Ver las computadoras del grupo conectadas por la VPN (Tailscale)
& "C:\Program Files\Tailscale\tailscale.exe" status
# Ver los contenedores de ESTA laptop: La Paz, Cochabamba y el panel, "Up (healthy)"
docker compose ps
# Ver los discos (volúmenes) donde cada nodo guarda sus datos
docker volume ls
# Ver los 6 nodos desde La Paz: cuáles responden y cuántas ventas tiene cada uno
.\demo.ps1 sql lapaz "SELECT * FROM resumen_ventas_por_nodo();"
# Como central (ADMIN): apagar y encender el nodo de un compañero (se ve en la página)
.\demo.ps1 apagar santacruz
.\demo.ps1 encender santacruz
```

### Preguntas
1. **¿Cómo se crea un nodo nuevo con la misma estructura que los demás?**
   > Todos los nodos usan la misma imagen (`postgres:16`) y el mismo bloque de configuración (`x-nodo-base` en el compose). Solo cambian sus variables: `NODO_ID`, `NODO_NOMBRE`, `NODO_DEPTOS` y `NODO_VENTAS`. Al arrancar por primera vez, `00_init_nodo.sh` lee esas variables y crea el esquema con los `CHECK` de sus departamentos.

2. **¿Por qué `wal_level=logical` y `max_prepared_transactions=50`?**
   > `wal_level=logical` hace que el registro de cambios (WAL) guarde la información necesaria para la **replicación lógica** del catálogo. `max_prepared_transactions` viene en 0 por defecto, lo que **desactiva el 2PC**. Con 50, cada nodo puede tener hasta 50 transacciones preparadas a la vez.

3. **¿Para qué sirven `tcp_keepalives_*` e `idle_in_transaction_session_timeout`?**
   > Para que una conexión con un nodo caído no quede abierta para siempre. Los *keepalives* detectan en unos 25 s que el otro lado ya no responde. El *timeout* cierra a los 5 minutos las sesiones que quedaron a mitad de una transacción, y así libera los bloqueos que tenían.

4. **¿Qué hace el configurador y por qué corre una sola vez?**
   > Espera a que los 6 nodos estén *healthy* y luego: suscribe los nodos 2–6 al catálogo, espera a que lleguen los 200 productos, carga los datos de prueba en cada nodo, conecta La Paz con los demás (postgres_fdw) y carga los datos financieros. Al terminar guarda la marca `configurado` en La Paz. Si se vuelve a ejecutar, ve la marca y no hace nada (es **idempotente**).

5. **¿Cómo se comunican los contenedores entre sí?**
   > Por la red de Docker `bolivia_red`. Cada contenedor tiene su **propia IP** y un nombre (`nodo2_santacruz`, etc.) que funciona como DNS. Se comunican por TCP/IP en el puerto 5432, igual que servidores separados en una red real.

6. **¿Por qué los puertos de afuera son 5431 a 5436 si PostgreSQL usa el 5432?**
   > Dentro de la red de Docker todos usan el 5432, porque cada uno es un servidor distinto. Hacia Windows hay que publicarlos en puertos diferentes, porque la PC tiene un solo 5432. Así se puede conectar DBeaver a cada nodo por separado.

7. **¿Cómo se pasaría esto a servidores reales en cada departamento?**
   > Se instala PostgreSQL 16 (o Docker) en cada servidor con los mismos parámetros, y se cambian los `host` de `docker-compose.yml`, `04_fdw_vistas.sql` y `configurar.sh` por las IP reales. Habría que agregar conexiones cifradas (SSL) y abrir el puerto en el firewall. El diseño y el SQL no cambian.

8. **¿Qué pasa con los datos si se apaga la computadora o se borra un contenedor?**
   > Se conservan. Los datos viven en los **volúmenes** `datos_nodo1` a `datos_nodo6`, que son independientes del contenedor. Solo se borran con `docker compose down -v`, que es lo que hace `.\demo.ps1 reiniciar`.

9. **¿Cuánta memoria usa el sistema completo?**
   > Se puede ver en vivo con `docker stats`. Cada nodo PostgreSQL usa poca memoria con estos datos, por eso los 6 corren en una laptop. Es una ventaja de los contenedores frente a 6 máquinas virtuales, que necesitarían un sistema operativo completo cada una.

---

## 2. Villagra Siles Carlos Andres — Nodo 2 Santa Cruz (fragmentación horizontal)

### Aporte
Implementó y comprobó la **fragmentación horizontal de VENTAS** por `departamento_id` en el nodo de mayor volumen (15.000 ventas). Definió las restricciones `CHECK` que impiden guardar ventas de otro departamento y el **esquema de rangos de ID** para que dos nodos nunca generen el mismo número. También hizo la **prueba de escalabilidad**, cargando 100.000 ventas más en Santa Cruz.

### Archivos
`scripts/01_esquema_local.sql` (tabla `ventas`, `chk_fragmento_ventas`, secuencias), `scripts/06_mas_ventas.sql`

### Demostración (en su laptop, con el usuario `carlos`)
```powershell
# Ver las ventas de Santa Cruz y su rango de IDs (empiezan en 20.000.001)
.\demo.ps1 sql santacruz "SELECT departamento_id, count(*) AS ventas, min(id_venta) AS primer_id, max(id_venta) AS ultimo_id FROM ventas GROUP BY 1;"
# Ver las reglas de fragmentación (CHECK) que tiene Santa Cruz
.\demo.ps1 sql santacruz "SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint WHERE conname LIKE 'chk_fragmento%';"
# Intentar guardar una venta de La Paz en Santa Cruz (DEBE dar error: fragmentación)
.\demo.ps1 sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);"
# Cargar 100000 ventas nuevas en Santa Cruz (prueba de escalabilidad)
.\demo.ps1 mas-ventas santacruz 100000
```

### Preguntas
1. **Escriba la fragmentación horizontal de VENTAS en álgebra relacional.**
   > FV2 = σ<sub>departamento_id = 'SC'</sub>(VENTAS). En general FVi = σ<sub>departamento_id ∈ deptos(nodo i)</sub>(VENTAS); por ejemplo FV4 = σ<sub>departamento_id ∈ {'TJ','CH'}</sub>(VENTAS).

2. **¿Qué impide, físicamente, que una venta de La Paz se guarde en Santa Cruz?**
   > La restricción `chk_fragmento_ventas CHECK (departamento_id IN ('SC'))`. La base de datos rechaza el INSERT, aunque lo intente un programa o un usuario: la regla no depende de la aplicación.

3. **¿Cómo se generan los ID para que no se repitan entre nodos?**
   > Cada nodo tiene su rango: nodo × 10.000.000. Los datos de prueba de Santa Cruz van del 20.000.001 al 20.015.000, y las secuencias empiezan en 21.000.000 para los registros nuevos. No hace falta preguntarle a ningún otro nodo para crear un ID.

4. **¿Por qué no usaron una secuencia central en La Paz?**
   > Porque cada venta tendría que consultar a La Paz por la red: si La Paz o el enlace se caen, nadie podría vender. Con rangos propios, cada nodo es **autónomo** al generar IDs.

5. **¿Cuántos ID nuevos le quedan a Santa Cruz?**
   > Desde 21.000.000 hasta 29.999.999: unos **9 millones** de registros nuevos por tabla. Si se acabaran, se puede ampliar el rango (por ejemplo, usar nodo × 1.000.000.000), porque las columnas son `bigint`.

6. **¿Qué resultado tuvo la prueba de escalabilidad?**
   > 100.000 ventas nuevas (unos 200.000 detalles) en **unos 11 segundos**. Después, la consulta nacional desde La Paz seguía tardando menos de un segundo. Como los datos están fragmentados, el crecimiento de Santa Cruz **no afecta** a los otros nodos.

7. **¿Qué índices tiene la tabla de ventas y para qué sirven?**
   > La clave primaria `id_venta`, `idx_ventas_fecha` (para reportes por fechas) e `idx_ventas_cliente` (para el historial de un cliente). Con más datos, los índices evitan leer la tabla completa.

8. **¿Se cumple la completitud y la disyunción de la fragmentación?**
   > **Completitud:** los 9 departamentos están en algún nodo (SC, LP, CB, TJ+CH, OR+PO, BE+PA). **Disyunción:** ningún departamento está en dos nodos, y el `CHECK` de cada nodo lo garantiza.

9. **¿Qué hay que cambiar si Santa Cruz se divide en dos nodos (por ejemplo, Norte y Sur)?**
   > Se agregaría una columna o regla de zona y se fragmentaría por (departamento, zona): un nodo nuevo en `docker-compose.yml`, ajustar los `CHECK`, agregar el servidor en `04_fdw_vistas.sql` y una rama más en las vistas `UNION ALL`. Las consultas de los usuarios no cambian.

---

## 3. Vallejos Aquino Luis Miguel — Nodo 3 Cochabamba (carga de datos y operaciones locales)

### Aporte
Se encargó de la **carga de datos de prueba** que se ejecuta en cada nodo con `generate_series`: clientes, almacenes, inventario, ventas y detalle, hasta llegar a las 50.000 ventas del país. Comprobó en Cochabamba que los datos son **coherentes** (que el total de cada venta coincide con su detalle). También probó el procedimiento **`registrar_venta()`**, que hace una venta completa usando solo datos del propio nodo.

### Archivos
`scripts/03_datos_prueba.sql`, `scripts/01_esquema_local.sql` (función `registrar_venta`)

### Demostración (en su laptop, con el usuario `luis`; Cochabamba corre en la laptop de Sergio y Luis lo maneja por la VPN)
```powershell
# Contar lo que tiene Cochabamba en cada tabla
.\demo.ps1 sql cochabamba "SELECT (SELECT count(*) FROM clientes_datos_generales) AS clientes, (SELECT count(*) FROM almacenes) AS almacenes, (SELECT count(*) FROM inventario) AS inventario, (SELECT count(*) FROM ventas) AS ventas, (SELECT count(*) FROM detalle_venta) AS detalles;"
# Comprobar que el total de cada venta es igual a la suma de su detalle (debe dar 0)
.\demo.ps1 sql cochabamba "SELECT count(*) AS ventas_con_total_incorrecto FROM ventas v WHERE total_bs <> (SELECT sum(subtotal) FROM detalle_venta d WHERE d.id_venta = v.id_venta);"
# Registrar una venta local en Cochabamba (usa solo datos de ese nodo)
.\demo.ps1 venta cochabamba
# Vender a un cliente de Santa Cruz desde Cochabamba (DEBE dar error: no pertenece a este nodo)
.\demo.ps1 sql cochabamba "SELECT registrar_venta(20000001, 10, 1);"
# Vender más de lo que hay en stock (DEBE dar error: stock insuficiente)
.\demo.ps1 sql cochabamba "SELECT registrar_venta(30000001, 10, 5000);"
```

### Preguntas
1. **¿Cómo generaron 50.000 ventas sin escribirlas a mano?**
   > Con `generate_series`, una función de PostgreSQL que genera una serie de números. Para cada número se arma una venta: un cliente del nodo, una fecha al azar entre enero y noviembre de 2026 y un empleado. El mismo script corre en los 6 nodos, y cada uno lee en `nodo_info` cuántas ventas le tocan.

2. **¿Cuántos datos tiene cada nodo?**
   > 400 clientes por departamento (3.600 en total), un almacén por departamento, 200 productos de inventario por almacén y entre 1 y 3 productos por venta. Las ventas son 11.000 (LP), 15.000 (SC), 10.000 (CB), 6.000 (TJ+CH), 5.000 (OR+PO) y 3.000 (BE+PA).

3. **¿Por qué la carga se hace en cada nodo y no desde La Paz?**
   > Porque cada nodo crea **sus propios** datos y respeta sus `CHECK`. Si La Paz enviara todo por la red sería más lento y se dependería del enlace. Además, es lo realista: cada sucursal genera sus datos.

4. **¿Cómo se calcula el `total_bs` de cada venta?**
   > Primero se insertan las ventas con total 0, luego el detalle con `subtotal = cantidad × precio`, y al final un `UPDATE` pone en cada venta la suma de sus subtotales. La consulta de la demostración comprueba que no hay ninguna venta con el total mal calculado.

5. **¿Qué hace `registrar_venta()` paso a paso?**
   > 1) Verifica que el cliente sea de este nodo. 2) Busca el precio en el catálogo **local** (la réplica). 3) Busca el inventario y lo **bloquea** con `FOR UPDATE`. 4) Verifica el stock. 5) Descuenta el inventario. 6) Inserta la venta y su detalle. Todo es una sola transacción: si algo falla, no queda nada a medias.

6. **¿Por qué la función usa `FOR UPDATE`?**
   > Para que dos cajeros que venden el mismo producto al mismo tiempo no lean el mismo stock y lo descuenten mal. El segundo espera a que el primero termine y lee el stock ya actualizado.

7. **¿Esa función necesita algún otro nodo para funcionar?**
   > No. Usa solo tablas locales: clientes, catálogo replicado, almacenes, inventario, ventas y detalle. Por eso una sucursal puede **vender aunque esté aislada** de la red (autonomía local).

8. **¿Qué es `ANALYZE` y por qué está al final de la carga?**
   > Calcula estadísticas de las tablas (cuántas filas hay y cómo se distribuyen los valores). El optimizador las usa para elegir el mejor plan. Después de una carga grande hay que actualizarlas para que las consultas sean rápidas.

9. **¿Se pueden agregar más tablas al proyecto, como empleados o proveedores?**
   > Sí, con los mismos criterios. EMPLEADOS se usa en cada sucursal, así que iría **fragmentada por departamento**. PROVEEDORES se consulta en todo el país y cambia poco, así que iría **replicada** como el catálogo.

---

## 4. Torrez Escalante Roberto — Nodo 4 Tarija y Chuquisaca (fragmentación derivada y mixta)

### Aporte
Trabajó en el **sub-nodo regional** que atiende dos departamentos (Tarija y Chuquisaca). Comprobó la **fragmentación derivada** de DETALLE_VENTA (cada detalle vive en el nodo de su venta) y de INVENTARIO (sigue a su almacén), y la **fragmentación mixta** de clientes. Además, armó el **JOIN distribuido** que cruza las ventas de Tarija con los datos de crédito que están en La Paz.

### Archivos
`scripts/01_esquema_local.sql` (`detalle_venta`, `inventario`), `scripts/04_fdw_vistas.sql` (vista `ventas_tarija_con_credito`)

### Demostración (en su laptop, con el usuario `roberto`)
```powershell
# Ver que el nodo 4 guarda ventas de dos departamentos: Tarija y Chuquisaca
.\demo.ps1 sql tarija "SELECT departamento_id, count(*) AS ventas FROM ventas GROUP BY 1 ORDER BY 1;"
# Comprobar que no hay detalles sin su venta (fragmentación derivada; debe dar 0)
.\demo.ps1 sql tarija "SELECT count(*) AS detalles_huerfanos FROM detalle_venta d LEFT JOIN ventas v USING (id_venta) WHERE v.id_venta IS NULL;"
# Ver los clientes del nodo por departamento: solo datos públicos (fragmentación mixta)
.\demo.ps1 sql tarija "SELECT departamento_id, count(*) AS clientes FROM clientes_datos_generales GROUP BY 1;"
# JOIN distribuido: ventas de Tarija + crédito que está en La Paz, agrupado por riesgo
.\demo.ps1 sql lapaz "SELECT calificacion_riesgo, count(*) AS ventas, sum(total_bs) AS total_bs FROM ventas_tarija_con_credito GROUP BY 1 ORDER BY 1;"
```

### Preguntas
1. **¿Qué es la fragmentación derivada? Escríbala.**
   > Es fragmentar una tabla **siguiendo** la fragmentación de otra con la que está relacionada. DETALLE_VENTA<sub>i</sub> = DETALLE_VENTA ⋉ VENTAS<sub>i</sub>: cada detalle va al nodo donde está su venta (semi-join por `id_venta`).

2. **¿Qué garantiza que un detalle no quede en un nodo distinto al de su venta?**
   > La **clave foránea local** `detalle_venta.id_venta → ventas`. Solo se puede insertar un detalle si su venta existe **en el mismo nodo**. La demostración muestra 0 detalles huérfanos.

3. **¿Por qué INVENTARIO también es derivada?**
   > Porque sigue a ALMACENES: cada almacén pertenece a un departamento, e INVENTARIO tiene clave foránea a `almacenes`. El stock de un almacén de Tarija solo puede estar en el nodo 4.

4. **¿Dónde está la fragmentación mixta en su nodo?**
   > En CLIENTES. Primero se fragmenta **verticalmente** (datos públicos FC1 / financieros FC2) y luego FC1 se fragmenta **horizontalmente** por departamento. Su nodo tiene los datos públicos de los clientes de Tarija y Chuquisaca.

5. **¿Por qué un nodo atiende dos departamentos?**
   > Lo define el enunciado: Chuquisaca tiene menos volumen y está cerca de Tarija. Un servidor por departamento costaría más sin beneficio. El `CHECK` del nodo acepta los dos: `departamento_id IN ('TJ','CH')`.

6. **¿Dónde se hace el JOIN de `ventas_tarija_con_credito`?**
   > En **La Paz**. postgres_fdw trae del nodo 4 las ventas y los clientes; el JOIN entre esas dos tablas se puede enviar al nodo 4, porque las dos están allí. El JOIN con `clientes_financiero` se hace en La Paz, que es donde está ese fragmento.

7. **¿Cómo se podría reducir lo que viaja por la red en ese JOIN?**
   > Con la técnica del **semi-join** vista en clase: enviar primero solo los `id_cliente` necesarios y traer únicamente las filas que coinciden, o filtrar antes (por ejemplo, solo clientes con riesgo D). Así viajan muchas menos filas.

8. **¿Para qué le sirve a la empresa esa consulta?**
   > Para el control de crédito: ver cuánto venden en Tarija los clientes con **riesgo alto** o con el crédito suspendido. Es el caso típico de consulta que cruza datos operativos (sucursal) con datos financieros (central).

9. **Si se separa Chuquisaca a su propio nodo, ¿qué pasa con los detalles de venta?**
   > Se moverían junto con sus ventas: se copian las ventas `CH` con sus detalles al nodo nuevo y luego se borran del nodo 4 (`ON DELETE CASCADE` borra los detalles). Después se cambia el `CHECK` del nodo 4 a solo `'TJ'`.

---

## 5. Aguilera Malale Angelica Alejandra — Nodo 5 Oruro y Potosí (replicación)

### Aporte
Configuró y probó la **replicación total del catálogo** en los nodos regionales: la **suscripción** de cada nodo a La Paz y el **disparador** que convierte la copia local en solo lectura. Demostró la **consistencia eventual**: con Oruro desconectado se cambia un precio en La Paz, y cuando Oruro vuelve a la red recibe el cambio solo.

### Archivos
`scripts/configurar.sh` (paso 1: suscripciones), `scripts/01_esquema_local.sql` (`trg_catalogo_solo_lectura`)

### Demostración (en su laptop, con el usuario `angelica`)
```powershell
# Contar los productos de la copia del catálogo en Oruro (replicación total)
.\demo.ps1 sql oruro "SELECT count(*) FROM productos_catalogo;"
# Ver la suscripción de Oruro al catálogo de La Paz
.\demo.ps1 sql oruro "SELECT subname, subenabled, subpublications FROM pg_subscription;"
# Intentar cambiar un precio en la copia de Oruro (DEBE dar error: réplica de solo lectura)
.\demo.ps1 sql oruro "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 10;"
# Simular que se corta el internet de Oruro (sigue encendido, pero aislado)
.\demo.ps1 cortar oruro
# SERGIO (en su laptop) cambia el precio del producto 10 a Bs 99.90 en La Paz: llega a todos menos a Oruro
.\demo.ps1 catalogo 10 99.90
# Devolver Oruro a la red
.\demo.ps1 reconectar oruro
# Ver el precio del producto 10 en Oruro (unos segundos después ya debe decir 99.90)
.\demo.ps1 sql oruro "SELECT id_producto, precio_unitario FROM productos_catalogo WHERE id_producto = 10;"
```

### Preguntas
1. **¿Qué es la replicación total y por qué solo la usaron en el catálogo?**
   > Que **todos** los nodos tengan una copia completa de la tabla. Conviene en tablas que se **leen mucho y cambian poco**, como el catálogo (se lee en cada venta). Las ventas cambian todo el tiempo: replicarlas en 6 nodos multiplicaría el trabajo y el tráfico.

2. **¿Qué diferencia hay entre una publicación y una suscripción?**
   > La **publicación** está en La Paz y dice qué se envía (`pub_catalogo`). La **suscripción** está en cada nodo regional y dice de dónde recibe (`sub_catalogo_nodo5_oruro`). Al crear la suscripción se copia la tabla completa y después solo llegan los cambios.

3. **Si el disparador bloquea los cambios en Oruro, ¿cómo llegan los cambios de La Paz?**
   > El proceso de replicación aplica los cambios en modo *replica*, y en ese modo los disparadores normales **no se ejecutan**. El disparador solo bloquea a los usuarios y programas locales.

4. **¿Qué es la consistencia eventual?**
   > Que las copias pueden estar **diferentes por un rato**, pero si no hay cambios nuevos, todas **terminan iguales**. Mientras Oruro estuvo aislado tenía el precio antiguo; al reconectarse lo recibió.

5. **Mientras Oruro estaba aislado, ¿vendía con el precio viejo? ¿Eso es un problema?**
   > Sí, vendía con el precio anterior. Es una decisión de diseño: es preferible vender con un precio desactualizado unos minutos que **dejar de vender**. Si el negocio exigiera precio exacto, habría que validar contra La Paz antes de cada venta y se perdería la autonomía.

6. **¿Cómo sabe La Paz desde dónde reenviar los cambios a Oruro?**
   > Cada suscripción tiene un **replication slot** en La Paz que guarda la última posición (LSN) que Oruro confirmó. La Paz conserva su WAL desde esa posición, y al reconectarse Oruro recibe todo lo pendiente, en orden.

7. **¿La replicación es síncrona o asíncrona?**
   > **Asíncrona.** La Paz confirma el cambio sin esperar a los nodos. Si fuera síncrona, un nodo caído **bloquearía** cualquier cambio de precio.

8. **¿Qué es el esquema de copia primaria (*Primary Copy*)?**
   > Que una sola copia (la de La Paz) puede modificarse y las demás solo reciben. Evita **conflictos**: si Oruro y Beni cambiaran el mismo precio a la vez con valores distintos, no habría forma clara de saber cuál vale.

9. **¿Cómo se monitorea si una réplica está atrasada?**
   > Desde La Paz con la vista `estado_replicacion`: muestra cada suscriptor, su estado y los `bytes_pendientes`. Si un nodo no aparece, está desconectado; si los bytes pendientes son mayores que 0, todavía está recibiendo cambios.

---

## 6. Lopez Rodriguez Brayan — Nodo 6 Beni y Pando (caídas y autonomía)

### Aporte
Hizo las **pruebas de fallo** sobre el nodo más alejado, Beni y Pando, que tiene la conexión más débil. Demostró que, con la red cortada, Beni **sigue vendiendo** (autonomía local) y los otros nodos siguen trabajando. También mostró cómo responden las consultas nacionales cuando falta un nodo, y el lado del **participante** en el 2PC: si Beni se cae a mitad de un traspaso, Santa Cruz hace ROLLBACK automático.

### Archivos
`demo.ps1` (comando `caida-traspaso`), `scripts/04_fdw_vistas.sql` (funciones tolerantes a fallos)

### Demostración
En **su laptop con Linux** (terminal, en la carpeta del proyecto):
```bash
# Alias para escribir menos
alias beni='docker exec -i nodo6_beni psql -U postgres -d bolivia -c'
# Ver sus ventas por departamento (Beni y Pando)
beni "SELECT departamento_id, count(*) AS ventas FROM ventas GROUP BY 1;"
# Cortar su conexión con el resto del país (sigue encendido, pero aislado)
sudo tailscale down
```
En la **laptop de Sergio**, mientras Beni está aislado:
```powershell
# Ver qué nodos responden desde La Paz: Beni debe aparecer SIN CONEXION
.\demo.ps1 sql lapaz "SELECT * FROM resumen_ventas_por_nodo();"
# Contar ventas del país usando solo los nodos que responden (tolerante a fallos)
.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales_disponibles();"
```
De nuevo en la **laptop de Brayan**:
```bash
# Registrar una venta local en Beni: funciona aunque esté aislado (autonomía local)
beni "SELECT registrar_venta((SELECT id_cliente FROM clientes_datos_generales ORDER BY random() LIMIT 1), (1 + floor(random()*200))::int, 1) AS id_venta_nueva;"
# Volver a conectarse: en la página Beni vuelve a verde
sudo tailscale up
```
Prueba del 2PC con caída (Sergio + Brayan):
```powershell
# SERGIO: traspaso Santa Cruz -> Beni con pausa; en la pausa Brayan ejecuta "sudo tailscale down"
.\demo.ps1 caida-traspaso
# Resultado: ROLLBACK en Santa Cruz. Después Brayan ejecuta "sudo tailscale up"
```

### Preguntas
1. **¿Por qué cortan la red en lugar de apagar el contenedor?**
   > Porque así se parece más a la realidad: el servidor de Beni sigue funcionando, pero **se perdió el enlace** con el resto del país. Es lo que pasa cuando falla el internet de una sucursal. Con `sudo tailscale down` la laptop de Brayan sale de la VPN de verdad, y se puede demostrar que Beni sigue vendiendo.

2. **¿Qué hace Beni mientras está aislado?**
   > Sigue registrando ventas con `registrar_venta()`, porque tiene localmente sus clientes, su inventario y su copia del catálogo. Lo único que no puede hacer es participar en traspasos ni recibir cambios de precio.

3. **¿Qué pasa con las ventas que Beni registró mientras estaba aislado?**
   > Quedan guardadas en Beni. Cuando vuelve la red, La Paz las ve de inmediato en `ventas_nacionales`, porque la vista consulta a Beni **en el momento**: no hay nada que sincronizar.

4. **¿Por qué `SELECT * FROM ventas_nacionales` falla con Beni caído?**
   > Porque la vista necesita los 6 fragmentos para reconstruir la tabla completa. Es mejor fallar que dar un **total nacional incompleto sin avisar**. Para esos casos está `ventas_nacionales_disponibles()`, que devuelve lo que hay y **avisa** qué nodo falta.

5. **¿Cómo funciona `resumen_ventas_por_nodo()`?**
   > Recorre los 6 nodos uno por uno y consulta cada uno dentro de un bloque `BEGIN ... EXCEPTION`. Si un nodo no responde, captura el error, lo marca como `SIN CONEXION` y **continúa** con los demás, en lugar de cancelar toda la consulta.

6. **¿Una consulta solo de Santa Cruz funciona con Beni caído?**
   > Sí. Con `WHERE departamento_id = 'SC'`, el optimizador sabe por los `CHECK` que solo necesita el nodo 2 y **no intenta conectarse** a Beni.

7. **En `caida-traspaso`, ¿qué votó Beni y qué hizo Santa Cruz?**
   > Beni **no llegó a votar**: se cortó la red antes del `PREPARE TRANSACTION`. Como no todos votaron SÍ, el coordinador decidió **abortar** y ejecutó ROLLBACK en Santa Cruz. El stock de Santa Cruz quedó igual que antes.

8. **¿Y qué pasó con la transacción que estaba abierta en Beni?**
   > No se llegó a preparar, así que no está guardada en disco. Cuando PostgreSQL detecta que la conexión se perdió, la **descarta sola** y libera sus bloqueos. Por eso en Beni no queda nada en `pg_prepared_xacts`.

9. **¿Cuánto tarda el sistema en darse cuenta de que Beni no responde?**
   > El coordinador usa `connect_timeout=3` y `tcp_user_timeout=4000`: en unos **4 segundos** sabe que Beni no responde. Las tablas foráneas de La Paz también usan `connect_timeout 3`.

---

## 7. Añez Moreno Ana Carolina — Nodo 1 La Paz (nodo central)

### Aporte
Implementó el **nodo central administrativo**. Creó el **catálogo maestro** de 200 productos y lo **publicó** para que llegue a todos los nodos. También creó el **fragmento vertical financiero** de clientes (límite de crédito, saldo, riesgo y estado), que existe solo en La Paz por seguridad. Además, preparó la bitácora del coordinador 2PC y comprobó que los datos financieros no se pueden consultar desde otro nodo.

### Archivos
`scripts/02_nodo_central.sql`, `scripts/05_clientes_financiero.sql`

### Demostración (todo es de lectura: lo puede ejecutar con su usuario `ana` desde cualquier laptop de la VPN, o en la de Sergio)
```powershell
# Ver que el catálogo maestro tiene 200 productos
.\demo.ps1 sql lapaz "SELECT count(*) AS productos, count(DISTINCT categoria) AS categorias FROM productos_catalogo;"
# Ver qué tabla publica La Paz para replicar a los demás nodos
.\demo.ps1 sql lapaz "SELECT pubname, tablename FROM pg_publication_tables;"
# Ver los datos financieros: cuántos clientes hay por calificación de riesgo
.\demo.ps1 sql lapaz "SELECT calificacion_riesgo, count(*) AS clientes, sum(saldo_pendiente) AS saldo_total FROM clientes_financiero GROUP BY 1 ORDER BY 1;"
# Buscar datos financieros en Beni (DEBE dar error: solo están en La Paz)
.\demo.ps1 sql beni "SELECT * FROM clientes_financiero LIMIT 1;"
# Unir datos públicos + financieros del cliente: CLIENTES = FC1 ⋈ FC2
.\demo.ps1 sql lapaz "SELECT id_cliente, razon_social, departamento_id, limite_credito, estado_credito FROM clientes_completos WHERE departamento_id = 'BE' LIMIT 5;"
```

### Preguntas
1. **¿Por qué La Paz es el nodo central y no Santa Cruz, que vende más?**
   > Lo define el enunciado: La Paz es la **sede administrativa** (auditoría, finanzas, catálogo). Que un nodo venda más no lo hace central; ser central significa tener los datos que **todos consultan o que deben controlarse en un solo lugar**.

2. **¿Qué datos de los clientes están solo en La Paz y por qué?**
   > Límite de crédito, saldo pendiente, calificación de riesgo y estado del crédito (`clientes_financiero`). Son datos **sensibles**: concentrarlos en un nodo permite controlar quién los ve y auditarlos. Las sucursales solo necesitan nombre, NIT, teléfono y dirección para vender.

3. **¿Cómo se relaciona `clientes_financiero` con los clientes de otros nodos si no hay clave foránea entre servidores?**
   > Por el mismo `id_cliente`, que es único en todo el país gracias a los rangos de ID por nodo. PostgreSQL no permite claves foráneas entre servidores, así que la relación se reconstruye con un JOIN en la vista `clientes_completos`.

4. **¿Por qué `clientes_completos` usa LEFT JOIN y no JOIN?**
   > Para no perder clientes. Si un cliente nuevo se registró en una sucursal y todavía no tiene ficha financiera, con JOIN desaparecería del resultado; con LEFT JOIN aparece con los datos financieros vacíos.

5. **¿Cómo se cargaron los datos financieros de clientes que están en otros nodos?**
   > `05_clientes_financiero.sql` lee los clientes de todo el país con la vista distribuida `clientes_nacionales` y crea una ficha por cliente. Usa `ON CONFLICT DO NOTHING` para que, si se ejecuta dos veces, no duplique datos.

6. **¿Qué es una publicación (`PUBLICATION`)?**
   > Es la definición, en el nodo que origina los cambios, de **qué tablas se replican**. `pub_catalogo` publica `productos_catalogo`. Cada nodo regional crea una suscripción a esa publicación y recibe los INSERT, UPDATE y DELETE.

7. **¿Qué controles tiene el catálogo para que no entren datos incorrectos?**
   > `precio_unitario > 0` con un `CHECK`, `codigo_barras` único, y nombre y categoría obligatorios. Como la réplica copia exactamente lo que acepta La Paz, validar en el maestro protege a los 6 nodos.

8. **¿Qué guarda La Paz además de sus propias ventas?**
   > El catálogo maestro, los datos financieros de **todos** los clientes, la bitácora del coordinador 2PC (`coordinador_2pc_log`), las tablas foráneas y vistas para consultar a los demás nodos, y la marca de configuración del sistema.

9. **Si La Paz se cae, ¿qué deja de funcionar y qué sigue funcionando?**
   > Siguen funcionando las **ventas en todos los nodos regionales**, porque usan su copia local del catálogo. Dejan de funcionar las consultas nacionales, los cambios de precio, los datos financieros y los traspasos (la bitácora 2PC está en La Paz). Es el punto débil conocido; la mejora es una réplica de respaldo (*standby*) de La Paz.

---

## 8. Candia Garvizu Daniel Esteban — Transparencia y optimización de consultas

### Aporte
Implementó la **transparencia de localización** con **postgres_fdw**: La Paz ve las tablas de los otros 5 nodos como tablas foráneas, y sobre ellas están las **vistas distribuidas** (`ventas_nacionales`, `clientes_nacionales`, `inventario_nacional`, etc.). Agregó los `CHECK` en las tablas foráneas para que el optimizador **descarte los nodos que no hacen falta**, y comprobó con `EXPLAIN` el **push-down** del filtro al nodo remoto.

### Archivos
`scripts/04_fdw_vistas.sql`

### Demostración (todo es de lectura sobre La Paz: con su usuario `daniel` desde cualquier laptop de la VPN, o en la de Sergio)
```powershell
# Ver los servidores remotos que conoce La Paz (uno por nodo)
.\demo.ps1 sql lapaz "SELECT srvname, srvoptions FROM pg_foreign_server ORDER BY 1;"
# Contar las tablas foráneas importadas de cada nodo
.\demo.ps1 sql lapaz "SELECT foreign_table_schema AS nodo, count(*) AS tablas FROM information_schema.foreign_tables GROUP BY 1 ORDER BY 1;"
# Contar todas las ventas del país con una sola consulta (transparencia)
.\demo.ps1 sql lapaz "SELECT count(*) FROM ventas_nacionales;"
# Ver el plan de la consulta y el SQL que se envía al nodo remoto (push-down)
.\demo.ps1 sql lapaz "EXPLAIN (VERBOSE, COSTS OFF) SELECT id_venta, total_bs FROM ventas_nacionales WHERE departamento_id = 'SC' AND total_bs > 500;"
```

### Preguntas
1. **¿Qué tipos de transparencia ofrece su sistema?**
   > **De localización:** el usuario no sabe en qué nodo está cada venta. **De fragmentación:** consulta `ventas_nacionales` como una sola tabla aunque sean 6 fragmentos. **De replicación:** cada nodo lee "el catálogo" sin saber que es una copia.

2. **¿Qué hace `IMPORT FOREIGN SCHEMA`?**
   > Crea automáticamente en La Paz una tabla foránea por cada tabla remota elegida (ventas, detalle, clientes, almacenes, inventario, traspasos y catálogo), con las mismas columnas. Cada nodo queda en su propio esquema: `nodo2`, `nodo3`, …, `nodo6`.

3. **¿Por qué agregaron `CHECK` a las tablas foráneas si el nodo remoto ya los tiene?**
   > Porque La Paz **no conoce** las restricciones del nodo remoto. El `CHECK` en la tabla foránea le dice al optimizador qué departamentos tiene cada nodo. Con `constraint exclusion`, una consulta con `WHERE departamento_id='SC'` solo va al nodo 2.

4. **¿Qué es el push-down y cómo se ve en el plan?**
   > Es ejecutar el filtro y la proyección **en el nodo remoto** en lugar de traer todas las filas a La Paz. En el `EXPLAIN VERBOSE` aparece la línea `Remote SQL: SELECT id_venta, total_bs FROM public.ventas WHERE (total_bs > 500)...`. Solo viajan las filas que cumplen la condición y solo las columnas pedidas.

5. **¿Por qué usaron `UNION ALL` y no `UNION`?**
   > `UNION` elimina duplicados, lo que obliga a ordenar o comparar todas las filas: es más lento. Como los fragmentos son **disjuntos** (ninguna venta está en dos nodos), no puede haber duplicados y `UNION ALL` da el mismo resultado más rápido.

6. **¿Qué es `fetch_size '10000'` en los servidores remotos?**
   > Cuántas filas trae postgres_fdw en cada viaje por la red. El valor por defecto es 100; con 10.000 se hacen muchos menos viajes en consultas grandes, porque el costo de la red depende mucho de la cantidad de mensajes.

7. **¿Cuál es la fórmula del costo de una consulta distribuida y qué término domina?**
   > Costo Total = costo de I/O + costo de CPU + **costo de red**. En una BDD domina la red, porque transmitir datos es mucho más lento que leerlos del disco local. Por eso las optimizaciones buscan que viaje la menor cantidad de datos.

8. **¿Por qué las vistas solo están en La Paz?**
   > Porque La Paz es el nodo de **consultas nacionales y auditoría**. Los nodos regionales trabajan con sus propios datos y no necesitan ver los de otros. Si hiciera falta, se podría repetir `04_fdw_vistas.sql` en otro nodo.

9. **¿Su sistema tiene transparencia de actualización? ¿Se puede hacer `INSERT` en `ventas_nacionales`?**
   > No: una vista con `UNION ALL` no se puede actualizar directamente. Para lograrlo habría que escribir un disparador `INSTEAD OF INSERT` que mire el `departamento_id` y envíe la fila a la tabla foránea del nodo correcto. Lo dejamos como mejora, porque las ventas siempre se registran en su nodo local.

---

## 9. Cruz Rojas Annett Alejandra — Coordinador 2PC, recuperación y concurrencia

### Aporte
Programó el **coordinador de transacciones distribuidas** en Python con el **Compromiso en Dos Fases** (2PC) nativo de PostgreSQL. Lo usó para el traspaso de inventario Santa Cruz → Beni. Implementó la **bitácora** de decisiones en La Paz, el comando **`recuperar`** para transacciones "en duda" y la detección de **interbloqueos distribuidos** por tiempo de espera. También probó la **concurrencia** con dos traspasos simultáneos del mismo producto.

### Archivos
`coordinador/coordinador_2pc.py`, `coordinador/Dockerfile`, tabla `coordinador_2pc_log` en `scripts/02_nodo_central.sql`

### Demostración
El 2PC solo lo ejecuta un COORDINADOR o el ADMIN: **Sergio** ejecuta los comandos en su laptop y **Annett** explica cada paso.
```powershell
# Traspaso 2PC: mover 5 unidades del producto 10 de Santa Cruz a Beni
.\demo.ps1 traspaso SC BE 10 5
# Ver la bitácora del coordinador 2PC (guardada en La Paz)
.\demo.ps1 sql lapaz "SELECT gid, origen, destino, cantidad, estado FROM coordinador_2pc_log ORDER BY creado DESC LIMIT 3;"
# Ver el registro del traspaso en cada nodo: SALIDA en Santa Cruz
.\demo.ps1 sql santacruz "SELECT gid, tipo, cantidad, nodo_contraparte FROM traspasos ORDER BY id_traspaso DESC LIMIT 2;"
# Ver el registro del traspaso en cada nodo: ENTRADA en Beni
.\demo.ps1 sql beni "SELECT gid, tipo, cantidad, nodo_contraparte FROM traspasos ORDER BY id_traspaso DESC LIMIT 2;"
```

Para la recuperación (prueba 11), entre **Sergio** y **Brayan**:
```powershell
# SERGIO - Traspaso 2PC con pausa de 15 s ENTRE la fase 1 y la fase 2
.\demo.ps1 traspaso SC BE 20 7 0 15
```
```bash
# BRAYAN - Cuando Sergio vea "ambos nodos estan PREPARADOS": cortar su conexión
sudo tailscale down
# Ver la transacción en duda guardada en el disco de Beni
docker exec nodo6_beni psql -U postgres -d bolivia -c "SELECT gid, prepared FROM pg_prepared_xacts;"
# Volver a conectarse
sudo tailscale up
```
```powershell
# SERGIO - Completar las transacciones 2PC que quedaron en duda tras la caída
.\demo.ps1 recuperar
```

### Preguntas
1. **¿Cuáles son los pasos del coordinador, en orden?**
   > 1) Registra el traspaso en la bitácora (`INICIADO`). 2) Se conecta a los dos nodos. 3) Abre una transacción en cada uno: resta stock en el origen y suma en el destino. 4) **Fase 1:** `PREPARE TRANSACTION` en los dos (`PREPARANDO`). 5) Guarda la decisión (`DECISION_COMMIT`). 6) **Fase 2:** `COMMIT PREPARED` en los dos (`COMPLETADO`). Si algo falla antes de la decisión, aborta.

2. **¿Qué es el `gid`?**
   > El **identificador global** de la transacción, por ejemplo `trp_20261204_153000_a1b2c3`. Es el mismo en los dos nodos y en la bitácora, y sirve para encontrar y resolver la transacción después de una caída.

3. **¿Por qué la decisión se guarda en la bitácora ANTES de la fase 2?**
   > Porque si el coordinador se cae a mitad de la fase 2, al volver tiene que saber qué decidió. Si no estuviera escrita, un nodo podría quedar confirmado y el otro no. Es la regla del *write-ahead*: primero se registra la decisión y después se ejecuta.

4. **¿Qué hace exactamente `recuperar`?**
   > Busca en cada nodo las transacciones preparadas (`pg_prepared_xacts`) cuyo gid empieza con `trp_`. Para cada una consulta la bitácora: si dice `DECISION_COMMIT`, `PENDIENTE_COMMIT` o `COMPLETADO`, hace `COMMIT PREPARED`; si no, hace `ROLLBACK PREPARED` (**presunción de aborto**).

5. **¿Una transacción preparada sobrevive si se reinicia el nodo?**
   > Sí. `PREPARE TRANSACTION` la guarda **en disco**, con sus bloqueos. Aunque el nodo se reinicie, sigue en `pg_prepared_xacts` hasta que alguien ejecute COMMIT o ROLLBACK PREPARED. Esa es la promesa del voto SÍ.

6. **¿Qué pasa si dos traspasos sacan el mismo producto de Santa Cruz al mismo tiempo?**
   > El coordinador lee el stock con `SELECT ... FOR UPDATE`, que **bloquea la fila**. El segundo traspaso espera, luego lee el stock ya descontado y sigue. En la prueba 12 Santa Cruz bajó **exactamente 20** (10 + 10): no hubo actualización perdida.

7. **¿Cómo detectan un interbloqueo distribuido?**
   > Por **tiempo de espera**. Cada conexión del coordinador usa `lock_timeout = 20s`: si un bloqueo tarda más, PostgreSQL da el error `LockNotAvailable` y el coordinador aborta todo, informando *"posible interbloqueo distribuido"*. Ningún nodo ve el ciclo completo de esperas, así que no lo detectaría solo.

8. **¿Por qué el coordinador corre en un contenedor aparte y no dentro de un nodo?**
   > Porque el coordinador es un **rol separado** de los participantes: puede coordinar entre cualquier par de nodos. Se ejecuta con `docker compose run` solo cuando hace falta (perfil `herramientas`). El `Dockerfile` instala Python 3.12 y `psycopg`, el conector de PostgreSQL.

9. **¿Qué pasa si se pide un traspaso entre dos departamentos del mismo nodo, como Tarija → Chuquisaca?**
   > El coordinador lo rechaza y avisa que es una **transacción local**, no distribuida: los dos almacenes están en el nodo 4 y basta una transacción normal. El 2PC solo se usa cuando hay **dos nodos** involucrados, porque tiene un costo (más mensajes y bloqueos más largos).

10. **¿Qué limitación tiene el 2PC y cómo se resolvería?**
    > Es **bloqueante**: si el coordinador se cae después de que todos votaron SÍ, los participantes quedan esperando con los recursos bloqueados hasta que vuelva. El **3PC** agrega una fase para evitar ese bloqueo, y los sistemas modernos usan consenso (Paxos o Raft) para replicar al coordinador.

---

## Consejos para la defensa en grupo

- **Cada uno presenta su parte en 2 o 3 minutos:** qué hizo (aporte), una demostración corta y una frase de por qué se diseñó así.
- **Si te preguntan algo de otra área**, responde lo general y di: *"Eso lo implementó mi compañero/a, ¿le permite completar?"*. Muestra trabajo en equipo.
- **Conozcan las ideas centrales de todo el proyecto** (fragmentación, replicación, 2PC, transparencia). Para eso está [PREGUNTAS_DEFENSA.md](PREGUNTAS_DEFENSA.md); este documento es para profundizar en la parte de cada uno.
- **Si un comando falla en vivo**, mantén la calma: revisa que Tailscale esté conectado, `.\demo.ps1 red-verificar` dice qué falta, y `.\demo.ps1 encender <tu nodo>` (o `.\demo.ps1 reconectar <tu nodo>` si lo cortaste) arreglan casi todo. Explica qué debería salir y por qué.
