"""
Panel web de monitoreo - BoliviaDistribucion S.A.
=================================================
Pagina web (http://localhost:8080) que:
  * muestra en vivo el estado de los 6 nodos (en linea / caido / red cortada / apagado)
    y, en modo red, si la COMPUTADORA de cada nodo esta conectada (aunque su base de datos este apagada)
  * muestra quien esta conectado a cada nodo (FDW, replicacion, coordinador, trabajadores)
  * pide usuario y clave: solo entran los trabajadores registrados en La Paz (tabla trabajadores)
  * permite SIMULAR CAIDAS: cortar la red, reconectar, apagar y encender un nodo
  * permite lanzar un traspaso 2PC (normal o con caida del destino) y ver su salida
  * permite al ADMIN registrar / dar de baja trabajadores

Se ejecuta en el contenedor "bolivia_panel" (misma imagen que el coordinador).
Para cortar/apagar nodos usa la API de Docker (/var/run/docker.sock), por eso
solo puede simular caidas de los nodos que corren en ESTA computadora.
Solo usa la libreria estandar de Python + psycopg.
"""
import http.client
import json
import os
import re
import secrets
import socket
import struct
import subprocess
import threading
import time
from collections import deque
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg

CLAVE_PG = os.environ.get("PGPASSWORD", "bolivia123")
PUERTO = int(os.environ.get("PANEL_PUERTO", "8080"))
RED = "bolivia_red"
CARPETA = os.path.dirname(os.path.abspath(__file__))

NODOS = {
    1: ("La Paz", "nodo1_lapaz", "Central: catalogo maestro, clientes financiero, 2PC"),
    2: ("Santa Cruz", "nodo2_santacruz", "Ventas e inventario de Santa Cruz"),
    3: ("Cochabamba", "nodo3_cochabamba", "Ventas e inventario de Cochabamba"),
    4: ("Tarija", "nodo4_tarija", "Ventas e inventario de Tarija y Chuquisaca"),
    5: ("Oruro", "nodo5_oruro", "Ventas e inventario de Oruro y Potosi"),
    6: ("Beni", "nodo6_beni", "Ventas e inventario de Beni y Pando"),
}
CONT_A_NODO = {c: n for n, (_, c, _) in NODOS.items()}
DEPTO_NODO = {"LP": 1, "SC": 2, "CB": 3, "TJ": 4, "OR": 5, "BE": 6}
NODO_DEPTO = {v: k for k, v in DEPTO_NODO.items()}
# Igual que el coordinador: en MODO RED los nodos remotos se alcanzan por IP:puerto
DIRECCION = {n: (os.environ.get(f"NODO{n}_HOST", c), int(os.environ.get(f"NODO{n}_PORT", "5432")))
             for n, (_, c, _) in NODOS.items()}

# Integrante que corre cada nodo en modo red (demo.ps1 lo toma de red.env)
RESPONSABLE = {n: os.environ.get(f"NODO{n}_RESPONSABLE", "").strip() for n in NODOS}
estado = {"nodos": {}, "actualizado": None}
eventos = deque(maxlen=60)
cambios = deque(maxlen=80)          # modificaciones detectadas en las bases de datos
# Tablas vigiladas: nombre en la base -> nombre que se muestra en la pagina
TABLAS = {"ventas": "ventas", "detalle_venta": "detalle de venta", "inventario": "inventario",
          "clientes_datos_generales": "clientes", "productos_catalogo": "catalogo (precios)",
          "traspasos": "traspasos", "clientes_financiero": "credito de clientes", "almacenes": "almacenes"}
# Registros que se muestran por base de datos (en este orden)
REGISTROS = {"ventas": "Ventas", "detalle_venta": "Detalle de ventas", "inventario": "Inventario",
             "clientes_datos_generales": "Clientes", "clientes_financiero": "Credito de clientes",
             "productos_catalogo": "Productos", "traspasos": "Traspasos", "almacenes": "Almacenes"}
historial = deque(maxlen=90)       # ultimos 3 minutos (un punto cada 2 s) para las graficas
sesiones = {}                      # token -> datos del trabajador
traspaso = {"activo": False, "lineas": [], "titulo": "", "inicio": None}
candado = threading.Lock()
SESION_HORAS = 8


def ahora():
    return datetime.now().strftime("%H:%M:%S")


def evento(texto, tipo="info"):
    eventos.appendleft({"hora": ahora(), "texto": texto, "tipo": tipo})


# ---------------------------------------------------------------- PostgreSQL
def conectar(n, timeout=2):
    host, port = DIRECCION[n]
    return psycopg.connect(host=host, port=port, dbname="bolivia", user="postgres",
                           password=CLAVE_PG, connect_timeout=timeout, autocommit=True,
                           application_name="panel_web",
                           options="-c statement_timeout=4000")


def consulta_central(sql, params=None):
    """Ejecuta en La Paz (donde vive el registro de trabajadores)."""
    with conectar(1, 3) as c:
        cur = c.execute(sql, params)
        return cur.fetchall() if cur.description else None


def clasificar(app, backend, usuario_bd):
    if backend == "walsender":
        return "Replicacion", f"Enviando catalogo a {app}"
    if backend == "logical replication worker" or backend.startswith("logical replication"):
        return "Replicacion", "Recibiendo catalogo de La Paz"
    if app == "postgres_fdw":
        return "FDW", "Consulta distribuida (postgres_fdw)"
    if app == "coordinador_2pc":
        return "Coordinador", "Coordinador 2PC (traspaso)"
    if "@" in (app or ""):
        return "Trabajador", f"Trabajador {app}"
    if app == "psql":
        return "Consola", "Consola psql"
    nombre = (app or "").lower()
    if not nombre:
        return "Herramienta", "Programa externo (VS Code SQLTools u otro)"
    for herramienta in ("sqltools", "pgadmin", "dbeaver", "datagrip", "heidisql", "navicat", "tableplus"):
        if herramienta in nombre:
            return "Herramienta", f"Programa de base de datos ({app})"
    return "Otro", app or backend


def sondear_nodo(n, salida):
    t0 = time.time()
    r = {"ok": False}
    try:
        with conectar(n) as c:
            r["ventas"] = c.execute("SELECT count(*) FROM ventas").fetchone()[0]
            r["clientes"] = c.execute("SELECT count(*) FROM clientes_datos_generales").fetchone()[0]
            r["productos"] = c.execute("SELECT count(*) FROM productos_catalogo").fetchone()[0]
            r["preparadas"] = c.execute("SELECT count(*) FROM pg_prepared_xacts").fetchone()[0]
            # Contadores de filas insertadas / modificadas / borradas desde que arranco el nodo:
            # si cambian entre una consulta y la siguiente, alguien modifico esa tabla
            r["contadores"] = {t: (i, u, d) for t, i, u, d in c.execute(
                "SELECT relname, n_tup_ins, n_tup_upd, n_tup_del FROM pg_stat_user_tables "
                "WHERE relname = ANY(%s)", (list(TABLAS),)).fetchall()}
            # Registros exactos de cada tabla que existe en esta base de datos
            existen = {t for (t,) in c.execute(
                "SELECT relname FROM pg_class WHERE relkind IN ('r','p') AND relnamespace = 'public'::regnamespace "
                "AND relname = ANY(%s)", (list(REGISTROS),)).fetchall()}
            tablas = [t for t in REGISTROS if t in existen]
            cuenta = dict(c.execute(" UNION ALL ".join(
                f"SELECT '{t}', count(*) FROM public.{t}" for t in tablas)).fetchall()) if tablas else {}
            r["registros"] = [{"tabla": REGISTROS[t], "cantidad": int(cuenta[t])} for t in tablas]
            r["total_registros"] = sum(x["cantidad"] for x in r["registros"])
            r["ultimas_ventas"] = [
                {"id": i, "fecha": f.strftime("%d/%m %H:%M:%S"), "orden": f.isoformat(), "depto": d,
                 "total": float(t), "cliente": cl}
                for i, f, d, t, cl in c.execute(
                    "SELECT v.id_venta, v.fecha_hora, v.departamento_id, v.total_bs, c.razon_social "
                    "FROM ventas v JOIN clientes_datos_generales c USING (id_cliente) "
                    "ORDER BY v.fecha_hora DESC, v.id_venta DESC LIMIT 5").fetchall()]
            filas = c.execute("""
                SELECT coalesce(application_name,''), coalesce(host(client_addr),'local'),
                       backend_type, coalesce(state,''), count(*)
                FROM pg_stat_activity
                WHERE pid <> pg_backend_pid()
                  AND backend_type IN ('client backend','walsender','logical replication worker')
                  AND coalesce(application_name,'') <> 'panel_web'
                GROUP BY 1,2,3,4 ORDER BY 3,1""").fetchall()
            r["conexiones"] = []
            for app, ip, backend, st, cnt in filas:
                tipo, desc = clasificar(app, backend, None)
                r["conexiones"].append({"tipo": tipo, "detalle": desc, "ip": ip,
                                        "estado": st or "activo", "cantidad": cnt})
            if n == 1:
                r["replicacion"] = [
                    {"suscriptor": s, "estado": e, "pendiente": b}
                    for s, e, b in c.execute(
                        "SELECT suscriptor, coalesce(estado,''), coalesce(bytes_pendientes,0) "
                        "FROM estado_replicacion ORDER BY 1").fetchall()
                ] if c.execute("SELECT to_regclass('estado_replicacion') IS NOT NULL").fetchone()[0] else []
                r["trabajadores"] = [
                    {"usuario": u, "nombre": no, "rol": ro, "nodo": nd, "ip": ip, "activo": ac,
                     "ultimo": ul.strftime("%d/%m %H:%M") if ul else ""}
                    for u, no, ro, nd, ip, ac, ul in c.execute(
                        "SELECT usuario, nombre, rol, nodo_id, ip_permitida, activo, ultimo_acceso "
                        "FROM trabajadores ORDER BY rol, nodo_id NULLS FIRST, usuario").fetchall()]
                r["accesos"] = [
                    {"hora": f.strftime("%d/%m %H:%M:%S"), "usuario": u, "ip": ip or "", "equipo": eq or "",
                     "accion": ac, "resultado": res, "motivo": mo or ""}
                    for f, u, ip, eq, ac, res, mo in c.execute(
                        "SELECT fecha_hora, usuario, ip, equipo, accion, resultado, motivo "
                        "FROM accesos ORDER BY id_acceso DESC LIMIT 25").fetchall()]
        r["ok"] = True
    except Exception as e:
        r["error"] = str(e).strip().splitlines()[0][:160] if str(e).strip() else type(e).__name__
        r["prueba"] = probar_computadora(*DIRECCION[n])
    r["ms"] = int((time.time() - t0) * 1000)
    salida[n] = r


# ---------------------------------------------------------------- Computadora conectada?
def _suma(datos):
    if len(datos) % 2:
        datos += b"\0"
    s = sum(struct.unpack(f"!{len(datos) // 2}H", datos))
    s = (s >> 16) + (s & 0xFFFF)
    s += s >> 16
    return ~s & 0xFFFF


def ping(host, timeout=1.0):
    """Ping ICMP (como el comando ping). True si la computadora responde."""
    try:
        ip = socket.gethostbyname(host)
        sock = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP)
    except OSError:
        return False
    try:
        ident = os.getpid() & 0xFFFF
        cab = struct.pack("!BBHHH", 8, 0, 0, ident, 1)
        datos = b"bolivia-panel"
        sock.sendto(struct.pack("!BBHHH", 8, 0, _suma(cab + datos), ident, 1) + datos, (ip, 0))
        limite = time.time() + timeout
        while time.time() < limite:
            sock.settimeout(max(0.05, limite - time.time()))
            paquete, origen = sock.recvfrom(1024)
            ihl = (paquete[0] & 0x0F) * 4                 # largo de la cabecera IP
            tipo, _, _, rid, _ = struct.unpack("!BBHHH", paquete[ihl:ihl + 8])
            if origen[0] == ip and tipo == 0 and rid == ident:
                return True
    except OSError:
        pass
    finally:
        sock.close()
    return False


def probar_computadora(host, port):
    """Cuando la base de datos no responde: averigua si al menos la computadora esta conectada.
    PUERTO_CERRADO = la computadora contesta pero PostgreSQL no esta encendido;
    PING = contesta al ping pero no al puerto (firewall sin abrir); NO = no se llega a la computadora."""
    try:
        socket.create_connection((host, port), timeout=1.2).close()
        return "PUERTO_ABIERTO"
    except ConnectionRefusedError:
        return "PUERTO_CERRADO"
    except OSError:
        pass
    return "PING" if ping(host) else "NO"


# ---------------------------------------------------------------- Docker API
class DockerSock(http.client.HTTPConnection):
    def __init__(self):
        super().__init__("localhost", timeout=10)

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(10)
        self.sock.connect("/var/run/docker.sock")


def docker(metodo, ruta, cuerpo=None):
    c = DockerSock()
    try:
        datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
        c.request(metodo, ruta, body=datos, headers={"Content-Type": "application/json"})
        resp = c.getresponse()
        texto = resp.read().decode(errors="replace")
        if resp.status >= 400:
            try:
                texto = json.loads(texto).get("message", texto)
            except ValueError:
                pass
            raise RuntimeError(texto)
        return json.loads(texto) if texto.strip() else None
    finally:
        c.close()


def contenedores_locales():
    """nombre -> {'corriendo': bool, 'en_red': bool}. None si no hay acceso a Docker."""
    try:
        lista = docker("GET", "/containers/json?all=1")
    except Exception:
        return None
    res = {}
    for ct in lista:
        for nombre in ct.get("Names", []):
            nombre = nombre.lstrip("/")
            if nombre in CONT_A_NODO:
                redes = (ct.get("NetworkSettings") or {}).get("Networks") or {}
                res[nombre] = {"corriendo": ct.get("State") == "running", "en_red": RED in redes}
    return res


# ---------------------------------------------------------------- Monitor
def detectar_cambios(n, depto, antes, ahora_):
    """Compara los contadores de dos consultas seguidas y anota lo que cambio."""
    partes = []
    for tabla, (i, u, d) in ahora_.items():
        i0, u0, d0 = antes.get(tabla, (i, u, d))
        if (i, u, d) == (i0, u0, d0) or i < i0:      # i < i0: el nodo se reinicio
            continue
        p = []
        if i > i0: p.append(f"+{i - i0} nuevas")
        if u > u0: p.append(f"{u - u0} modificadas")
        if d > d0: p.append(f"{d - d0} borradas")
        partes.append({"tabla": TABLAS[tabla], "detalle": ", ".join(p)})
    if partes:
        cambios.appendleft({"hora": ahora(), "nodo": n, "depto": depto, "partes": partes})


def operaciones(antes, ahora_):
    """Filas insertadas + modificadas + borradas entre dos consultas."""
    total = 0
    for tabla, (i, u, d) in ahora_.items():
        i0, u0, d0 = antes.get(tabla, (i, u, d))
        if i < i0:
            return 0                                 # el nodo se reinicio
        total += (i - i0) + (u - u0) + (d - d0)
    return total


def ciclo_monitor():
    anterior = {}
    contadores = {}
    t_anterior = time.time()
    while True:
        salida = {}
        hilos = [threading.Thread(target=sondear_nodo, args=(n, salida), daemon=True) for n in NODOS]
        for h in hilos:
            h.start()
        limite = time.time() + 5
        for h in hilos:
            h.join(max(0.1, limite - time.time()))
        locales = contenedores_locales()
        t_ahora = time.time()
        dt = max(t_ahora - t_anterior, 0.5)
        t_anterior = t_ahora
        punto = {"hora": ahora(), "ops": {}, "registros": {}}
        nuevo = {}
        for n, (depto, cont, rol) in NODOS.items():
            r = salida.get(n) or {"ok": False, "error": "sin respuesta (tiempo agotado)", "ms": 5000}
            if locales is None:
                ubic = "desconocida"
            elif cont in locales:
                ubic = "esta computadora"
            else:
                ubic = "otra computadora"
            d = locales.get(cont) if locales else None
            prueba = r.get("prueba")
            # Estado de la COMPUTADORA y de la BASE DE DATOS por separado
            equipo, motivo = True, ""
            if r["ok"]:
                est = "EN LINEA"
            elif d and not d["corriendo"]:
                est, motivo = "APAGADO", "servidor apagado"
            elif d and not d["en_red"]:
                est, motivo, equipo = "RED CORTADA", "red cortada (simulacion)", False
            elif d:
                est, motivo = "CAIDO", "no responde"
            elif prueba in ("PUERTO_CERRADO", "PUERTO_ABIERTO"):
                est, motivo = "APAGADO", "la computadora esta conectada pero su base de datos no esta encendida"
            elif prueba == "PING":
                est, motivo = "CAIDO", "la computadora responde pero el puerto esta bloqueado (falta demo.ps1 red-firewall)"
            else:
                est, motivo, equipo = "CAIDO", "no se llega a la computadora (VPN o Docker apagados)", False
            host, port = DIRECCION[n]
            nuevo[n] = dict(r, id=n, depto=depto, contenedor=cont, rol=rol, estado=est,
                            ubicacion=ubic, local=bool(d), direccion=f"{host}:{port}",
                            equipo_conectado=equipo, motivo=motivo)
            antes = anterior.get(n)
            if antes and antes[1] != equipo:
                evento(f"Computadora de {depto} ({host}): {'CONECTADA' if equipo else 'NO CONECTADA'}",
                       "ok" if equipo else "error")
            if antes and antes[0] != est:
                tipo = "ok" if est == "EN LINEA" else "error"
                evento(f"Nodo {n} - {depto}: {antes[0]} -> {est}", tipo)
            anterior[n] = (est, equipo)
            if r.get("contadores"):
                if n in contadores:
                    detectar_cambios(n, depto, contadores[n], r["contadores"])
                    punto["ops"][n] = round(operaciones(contadores[n], r["contadores"]) / dt, 1)
                contadores[n] = r["contadores"]
            else:
                contadores.pop(n, None)
            if r["ok"]:
                punto["registros"][n] = r["total_registros"]
        with candado:
            estado["nodos"] = nuevo
            estado["actualizado"] = ahora()
            historial.append(punto)
        time.sleep(2)


# ---------------------------------------------------------------- Permisos
def puede_controlar(ses, n):
    return ses["rol"] == "ADMIN" or (ses["rol"] == "OPERADOR" and ses["nodo"] == n)


def puede_traspasar(ses):
    return ses["rol"] in ("ADMIN", "COORDINADOR")


def auditar(ses, accion, resultado="PERMITIDO", motivo=None):
    try:
        consulta_central("SELECT registrar_evento(%s,%s,%s,%s,%s,%s)",
                         (ses["usuario"], ses["ip"], "panel web", accion, resultado, motivo))
    except Exception:
        pass  # si La Paz esta caida, la accion igual se registra en los eventos del panel


# ---------------------------------------------------------------- Traspaso 2PC
LIMPIAR_ANSI = re.compile(r"\x1b\[[0-9;]*m")


def correr_traspaso(ses, origen, destino, producto, cantidad, modo):
    n_des = DEPTO_NODO[destino]
    cont_des = NODOS[n_des][1]
    cmd = ["python", "-u", os.path.join(CARPETA, "coordinador_2pc.py"), "traspaso",
           "--origen", origen, "--destino", destino,
           "--producto", str(producto), "--cantidad", str(cantidad)]
    if modo == "caida":
        cmd += ["--pausa", "12"]
    entorno = dict(os.environ, PYTHONUNBUFFERED="1", APP_USUARIO=ses["usuario"])
    cortado = False

    def agregar(t):
        with candado:
            traspaso["lineas"].append(t)

    try:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=entorno)
        if modo == "caida":
            def cortar_luego():
                nonlocal cortado
                time.sleep(5)
                try:
                    docker("POST", f"/networks/{RED}/disconnect", {"Container": cont_des, "Force": True})
                    cortado = True
                    agregar(f">>> SIMULACION: se corto la red de {cont_des} (el destino se cae)")
                    evento(f"Simulacion: red de {cont_des} cortada durante el traspaso", "error")
                except Exception as e:
                    agregar(f">>> No se pudo cortar {cont_des}: {e}")
            threading.Thread(target=cortar_luego, daemon=True).start()
        resto = b""
        while True:
            trozo = p.stdout.read1(4096) if hasattr(p.stdout, "read1") else p.stdout.read(1)
            if not trozo:
                break
            resto += trozo
            partes = re.split(rb"[\r\n]", resto)
            resto = partes.pop()
            for linea in partes:
                t = LIMPIAR_ANSI.sub("", linea.decode("utf-8", errors="replace")).rstrip()
                if t:
                    agregar(t)
        if resto.strip():
            agregar(LIMPIAR_ANSI.sub("", resto.decode("utf-8", errors="replace")))
        codigo = p.wait()
        agregar(f"--- fin del traspaso (codigo {codigo}) ---")
    except Exception as e:
        agregar(f"ERROR: {e}")
    finally:
        if cortado:
            try:
                docker("POST", f"/networks/{RED}/connect", {"Container": cont_des})
                agregar(f">>> Se reconecto {cont_des} a la red")
                evento(f"Simulacion: {cont_des} reconectado", "ok")
            except Exception as e:
                agregar(f">>> No se pudo reconectar {cont_des}: {e}")
        with candado:
            traspaso["activo"] = False


def correr_comando(lineas_cmd, titulo):
    def tarea():
        try:
            out = subprocess.run(lineas_cmd, capture_output=True, text=True, timeout=120,
                                 env=dict(os.environ, PYTHONUNBUFFERED="1"))
            texto = LIMPIAR_ANSI.sub("", out.stdout + out.stderr)
            with candado:
                traspaso["lineas"].extend([l for l in texto.splitlines() if l.strip()])
                traspaso["lineas"].append("--- fin ---")
        except Exception as e:
            with candado:
                traspaso["lineas"].append(f"ERROR: {e}")
        finally:
            with candado:
                traspaso["activo"] = False
    with candado:
        traspaso.update(activo=True, lineas=[], titulo=titulo, inicio=ahora())
    threading.Thread(target=tarea, daemon=True).start()


# ---------------------------------------------------------------- HTTP
class Manejador(BaseHTTPRequestHandler):
    server_version = "PanelBolivia/1.0"

    def log_message(self, *a):
        pass

    # ----- utilidades
    def responder(self, codigo, datos, tipo="application/json; charset=utf-8", cookie=None):
        cuerpo = datos if isinstance(datos, bytes) else json.dumps(datos, default=str).encode()
        self.send_response(codigo)
        self.send_header("Content-Type", tipo)
        self.send_header("Content-Length", str(len(cuerpo)))
        self.send_header("Cache-Control", "no-store")
        if cookie is not None:
            self.send_header("Set-Cookie", cookie)
        self.end_headers()
        self.wfile.write(cuerpo)

    def cuerpo(self):
        largo = int(self.headers.get("Content-Length") or 0)
        if not largo:
            return {}
        try:
            return json.loads(self.rfile.read(largo).decode())
        except ValueError:
            return {}

    def ip_cliente(self):
        return self.headers.get("X-Forwarded-For") or self.client_address[0]

    def sesion(self):
        m = re.search(r"panel_sesion=([A-Za-z0-9_\-]+)", self.headers.get("Cookie") or "")
        if not m:
            return None
        s = sesiones.get(m.group(1))
        if s and s["vence"] > time.time():
            return s
        sesiones.pop(m.group(1), None)
        return None

    # ----- GET
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            with open(os.path.join(CARPETA, "panel.html"), "rb") as f:
                return self.responder(200, f.read(), "text/html; charset=utf-8")
        ses = self.sesion()
        if self.path == "/api/estado":
            if not ses:
                return self.responder(401, {"error": "Debe iniciar sesion"})
            with candado:
                nodos = [estado["nodos"].get(n) for n in NODOS if estado["nodos"].get(n)]
                datos = {
                    "usuario": {k: ses[k] for k in ("usuario", "nombre", "rol", "nodo")},
                    "actualizado": estado["actualizado"],
                    "nodos": nodos,
                    "eventos": list(eventos),
                    "cambios": list(cambios),
                    "historial": list(historial),
                    "traspaso": {"activo": traspaso["activo"], "titulo": traspaso["titulo"],
                                 "inicio": traspaso["inicio"], "lineas": traspaso["lineas"][-80:]},
                }
            central = next((x for x in nodos if x["id"] == 1), {})
            todos = central.get("trabajadores", [])
            responsables = {}
            for t in todos:
                if t["rol"] == "OPERADOR" and t["activo"] and t["nodo"]:
                    responsables.setdefault(t["nodo"], []).append(t["nombre"])
            for x in nodos:
                # En modo red manda el nombre del integrante que corre el nodo (red.env)
                x["responsable"] = RESPONSABLE.get(x["id"]) or ", ".join(responsables.get(x["id"], [])) or "-"
            ventas = [v for x in nodos for v in x.get("ultimas_ventas", [])]
            datos["ultimas_ventas"] = sorted(ventas, key=lambda v: v["orden"], reverse=True)[:12]
            datos["trabajadores"] = todos if ses["rol"] == "ADMIN" else []
            datos["accesos"] = central.get("accesos", []) if ses["rol"] in ("ADMIN", "ANALISTA") else []
            for x in datos["nodos"]:
                x["puede"] = puede_controlar(ses, x["id"])
            datos["puede_traspasar"] = puede_traspasar(ses)
            return self.responder(200, datos)
        self.responder(404, {"error": "no existe"})

    # ----- POST
    def do_POST(self):
        datos = self.cuerpo()
        if self.path == "/api/login":
            return self.login(datos)
        ses = self.sesion()
        if not ses:
            return self.responder(401, {"error": "Debe iniciar sesion"})
        if self.path == "/api/logout":
            sesiones.pop(ses["token"], None)
            auditar(ses, "logout panel web", "INFO")
            return self.responder(200, {"ok": True}, cookie="panel_sesion=; Max-Age=0; Path=/")
        m = re.fullmatch(r"/api/nodo/(\w+)/(cortar|reconectar|apagar|encender)", self.path)
        if m:
            return self.accion_nodo(ses, m.group(1), m.group(2))
        if self.path == "/api/traspaso":
            return self.traspaso(ses, datos)
        if self.path == "/api/recuperar":
            if not puede_traspasar(ses):
                return self.responder(403, {"error": "Solo ADMIN o COORDINADOR"})
            if traspaso["activo"]:
                return self.responder(409, {"error": "Ya hay una operacion en curso"})
            auditar(ses, "recuperar 2PC (panel web)")
            correr_comando(["python", "-u", os.path.join(CARPETA, "coordinador_2pc.py"), "recuperar"],
                           "Recuperacion de transacciones 2PC pendientes")
            return self.responder(200, {"ok": True})
        if self.path == "/api/trabajadores":
            return self.guardar_trabajador(ses, datos)
        self.responder(404, {"error": "no existe"})

    def login(self, datos):
        usuario = (datos.get("usuario") or "").strip().lower()
        clave = datos.get("clave") or ""
        ip = self.ip_cliente()
        if not usuario or not clave:
            return self.responder(400, {"error": "Escriba usuario y clave"})
        try:
            fila = consulta_central("SELECT * FROM verificar_acceso(%s,%s,NULL,%s,%s)",
                                    (usuario, clave, f"panel web ({ip})", "login panel web"))[0]
        except Exception:
            return self.responder(503, {"error": "No se puede verificar: el nodo central (La Paz) "
                                                 "no responde. El registro de trabajadores vive alli."})
        resultado, nombre, rol, nodo, motivo = fila
        if resultado != "PERMITIDO":
            evento(f"Acceso DENEGADO al panel: '{usuario}' ({motivo})", "error")
            return self.responder(403, {"error": f"Acceso denegado: {motivo}"})
        token = secrets.token_urlsafe(24)
        sesiones[token] = {"token": token, "usuario": usuario, "nombre": nombre, "rol": rol,
                           "nodo": nodo, "ip": ip, "vence": time.time() + SESION_HORAS * 3600}
        evento(f"{nombre} ({rol}) entro al panel", "ok")
        return self.responder(200, {"ok": True},
                              cookie=f"panel_sesion={token}; HttpOnly; SameSite=Strict; Path=/")

    def accion_nodo(self, ses, cont, accion):
        n = CONT_A_NODO.get(cont)
        if not n:
            return self.responder(404, {"error": "Nodo desconocido"})
        if not puede_controlar(ses, n):
            auditar(ses, f"{accion} {cont} (panel web)", "DENEGADO", "sin permiso sobre ese nodo")
            return self.responder(403, {"error": f"Su rol ({ses['rol']}) no puede controlar {cont}"})
        locales = contenedores_locales()
        if locales is None:
            return self.responder(503, {"error": "El panel no tiene acceso a Docker"})
        if cont not in locales:
            return self.responder(409, {"error": f"{cont} corre en otra computadora: solo su dueno "
                                                 "puede simular la caida desde su propio panel"})
        try:
            if accion == "cortar":
                docker("POST", f"/networks/{RED}/disconnect", {"Container": cont, "Force": True})
            elif accion == "reconectar":
                docker("POST", f"/networks/{RED}/connect", {"Container": cont})
            elif accion == "apagar":
                docker("POST", f"/containers/{cont}/stop?t=5")
            else:
                docker("POST", f"/containers/{cont}/start")
        except Exception as e:
            return self.responder(500, {"error": str(e)[:200]})
        texto = {"cortar": "corto la red de", "reconectar": "reconecto", "apagar": "apago",
                 "encender": "encendio"}[accion]
        evento(f"{ses['nombre']} {texto} {cont}", "error" if accion in ("cortar", "apagar") else "ok")
        auditar(ses, f"{accion} {cont} (panel web)")
        return self.responder(200, {"ok": True})

    def traspaso(self, ses, d):
        if not puede_traspasar(ses):
            auditar(ses, "traspaso (panel web)", "DENEGADO", "rol sin permiso")
            return self.responder(403, {"error": "Solo ADMIN o COORDINADOR pueden hacer traspasos"})
        origen, destino = d.get("origen"), d.get("destino")
        modo = d.get("modo", "normal")
        try:
            producto, cantidad = int(d.get("producto")), int(d.get("cantidad"))
        except (TypeError, ValueError):
            return self.responder(400, {"error": "Producto y cantidad deben ser numeros"})
        if origen not in DEPTO_NODO or destino not in DEPTO_NODO or origen == destino:
            return self.responder(400, {"error": "Origen y destino deben ser departamentos distintos"})
        if modo == "caida":
            locales = contenedores_locales() or {}
            if NODOS[DEPTO_NODO[destino]][1] not in locales:
                return self.responder(409, {"error": "Para simular la caida, el nodo destino debe "
                                                     "correr en esta computadora"})
        with candado:
            if traspaso["activo"]:
                return self.responder(409, {"error": "Ya hay un traspaso en curso"})
            titulo = f"Traspaso {origen} -> {destino}, producto {producto}, {cantidad} u." + \
                     (" (con caida del destino)" if modo == "caida" else "")
            traspaso.update(activo=True, lineas=[], titulo=titulo, inicio=ahora())
        auditar(ses, titulo + " (panel web)")
        evento(f"{ses['nombre']} inicio: {titulo}", "info")
        threading.Thread(target=correr_traspaso, daemon=True,
                         args=(ses, origen, destino, producto, cantidad, modo)).start()
        return self.responder(200, {"ok": True})

    def guardar_trabajador(self, ses, d):
        if ses["rol"] != "ADMIN":
            auditar(ses, "modificar trabajadores (panel web)", "DENEGADO", "solo ADMIN")
            return self.responder(403, {"error": "Solo el ADMIN puede registrar trabajadores"})
        usuario = (d.get("usuario") or "").strip().lower()
        if not re.fullmatch(r"[a-z0-9_.]{3,30}", usuario):
            return self.responder(400, {"error": "Usuario invalido (3-30 letras/numeros)"})
        try:
            if d.get("solo_estado"):
                if usuario == ses["usuario"]:
                    return self.responder(400, {"error": "No puede darse de baja a si mismo"})
                consulta_central("UPDATE trabajadores SET activo = NOT activo WHERE usuario=%s", (usuario,))
                auditar(ses, f"alta/baja de trabajador {usuario}")
                return self.responder(200, {"ok": True})
            rol = d.get("rol")
            nodo = int(d["nodo"]) if str(d.get("nodo") or "").strip() else None
            ip = (d.get("ip") or "").strip() or None
            nombre = (d.get("nombre") or "").strip()
            clave = d.get("clave") or ""
            existe = consulta_central("SELECT 1 FROM trabajadores WHERE usuario=%s", (usuario,))
            if not existe:
                if not nombre or len(clave) < 6:
                    return self.responder(400, {"error": "Nombre y clave (min. 6) son obligatorios"})
                consulta_central(
                    "INSERT INTO trabajadores (usuario,nombre,clave_hash,rol,nodo_id,ip_permitida) "
                    "VALUES (%s,%s,crypt(%s,gen_salt('bf')),%s,%s,%s)",
                    (usuario, nombre, clave, rol, nodo, ip))
                auditar(ses, f"registro trabajador {usuario} ({rol})")
            else:
                consulta_central(
                    "UPDATE trabajadores SET nombre=coalesce(nullif(%s,''),nombre), rol=%s, nodo_id=%s, "
                    "ip_permitida=%s WHERE usuario=%s", (nombre, rol, nodo, ip, usuario))
                if clave:
                    if len(clave) < 6:
                        return self.responder(400, {"error": "La clave debe tener al menos 6 caracteres"})
                    consulta_central("UPDATE trabajadores SET clave_hash=crypt(%s,gen_salt('bf')) "
                                     "WHERE usuario=%s", (clave, usuario))
                auditar(ses, f"modifico trabajador {usuario}")
        except psycopg.Error as e:
            return self.responder(400, {"error": str(e).splitlines()[0][:200]})
        except Exception as e:
            return self.responder(503, {"error": f"La Paz no responde: {e}"[:200]})
        return self.responder(200, {"ok": True})


if __name__ == "__main__":
    evento("Panel iniciado", "info")
    threading.Thread(target=ciclo_monitor, daemon=True).start()
    print(f"Panel web escuchando en http://localhost:{PUERTO}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PUERTO), Manejador).serve_forever()
