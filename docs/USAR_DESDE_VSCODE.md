# Trabajar desde VS Code (sin escribir comandos en PowerShell)

Todo se puede hacer desde VS Code: consultar y modificar cada base de datos con la extensión **SQLTools**, y ejecutar los comandos del sistema desde el menú de **tareas**. Las modificaciones aparecen en la página web (`http://localhost:8080`) en *Actividad en vivo*.

## 1. Instalar (una sola vez)

Al abrir la carpeta del proyecto, VS Code avisa: *"Este espacio de trabajo tiene extensiones recomendadas"* → **Instalar todo**. Son:
- **SQLTools** (`mtxr.sqltools`)
- **SQLTools PostgreSQL Driver** (`mtxr.sqltools-driver-pg`)

Si no aparece el aviso: barra izquierda → Extensiones (Ctrl+Shift+X) → busca `SQLTools PostgreSQL` → Instalar.

## 2. Conectarse a un nodo

1. Barra izquierda → icono de **SQLTools** (un cilindro).
2. Ya están las 6 conexiones: `Nodo 1 - La Paz` ... `Nodo 6 - Beni` (archivo `.vscode/settings.json`).
3. Clic en el nodo → se conecta (el sistema debe estar encendido).
4. Se pueden explorar las tablas en el árbol y ver sus datos con el icono de la lupa.

## 3. Ejecutar consultas

En la carpeta `consultas/` hay un archivo por nodo con consultas listas y comentadas:

| Archivo | Nodo |
|---|---|
| `consultas/nodo1_lapaz.sql` | La Paz (incluye consultas nacionales, cambiar precios, auditoría) |
| `consultas/nodo2_santacruz.sql` ... `nodo6_beni.sql` | Cada nodo regional |

1. Abre el archivo de tu nodo.
2. Pon el cursor sobre una consulta y presiona **Ctrl+E Ctrl+E** (o selecciona líneas → clic derecho → *Run Selected Query*).
3. Si pregunta la conexión, elige tu nodo. El resultado sale en una pestaña al lado.

Prueba para la presentación: en `nodo6_beni.sql` ejecuta la línea `SELECT registrar_venta(...)` y mira la página web: aparece `Nodo 6 - Beni: ventas +1 nuevas` y la venta en verde en *Últimas ventas del país*. En *Conexiones* se ve `Programa externo (VS Code SQLTools u otro)`.

## 4. Ejecutar los comandos del sistema sin escribirlos

Menú **Terminal → Run Task...** (o Ctrl+Shift+P → `Tasks: Run Task`):

| Tarea | Equivale a |
|---|---|
| 1. Iniciar sistema (pide usuario y clave) | `.\demo.ps1 iniciar` |
| 2. Iniciar sesion | `.\demo.ps1 login` |
| 3. Abrir pagina web de monitoreo | `.\demo.ps1 panel` |
| 4. Estado de los nodos | `.\demo.ps1 estado` |
| 5. Monitor en vivo | `.\demo.ps1 monitor` |
| 6 / 7. Cortar / Reconectar un nodo | `.\demo.ps1 cortar <nodo>` (pregunta cuál) |
| 8. Venta local en un nodo | `.\demo.ps1 venta <nodo>` |
| 9. Traspaso 2PC | `.\demo.ps1 traspaso SC BE 10 5` |
| 10. Caída de Beni a mitad del traspaso | `.\demo.ps1 caida-traspaso` |
| 11 / 12. Quién tiene la sesión / Cerrar sesión | `quien` / `logout` |

Las tareas abren la terminal de VS Code; cuando piden usuario y clave, se escriben ahí.

## 5. Modo red (cada nodo en otra laptop)

En `.vscode/settings.json`, en la conexión del nodo que está en otra laptop, cambia `"server": "localhost"` por la IP de la VPN de esa laptop (el puerto no cambia). Tu propio nodo queda con `localhost`.

## Importante

- SQLTools entra **directo** a la base con el usuario `postgres`: no pasa por el usuario/clave de trabajador de `demo.ps1`. Por eso los permisos por rol **no** se aplican ahí (en producción cada trabajador tendría su propio usuario de PostgreSQL). La página web sí lo ve conectado y registra lo que modifica.
- Las reglas del sistema distribuido **sí** se aplican: si intentas guardar una venta de La Paz en Santa Cruz o cambiar un precio en una réplica, PostgreSQL da error (CHECK y trigger), igual que desde PowerShell.
