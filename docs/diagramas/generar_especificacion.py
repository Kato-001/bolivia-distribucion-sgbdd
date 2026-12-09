"""
Genera especificacion.json: la descripcion de los diagramas que el script
generar_diagramas_ea.ps1 construye en Enterprise Architect.

Las tablas y columnas se leen de esquema_nodo1_lapaz.json y
esquema_nodo2_santacruz.json (extraidos de los nodos reales), asi los
diagramas coinciden exactamente con la base de datos.
"""
import json
import os
import re

AQUI = os.path.dirname(os.path.abspath(__file__))


def cargar(nombre):
    with open(os.path.join(AQUI, f"esquema_{nombre}.json"), encoding="utf-8") as f:
        return {t["tabla"]: t for t in json.load(f)}


def columna(c):
    tipo, largo, prec, esc = c["tipo"], "", "", ""
    m = re.fullmatch(r"character varying\((\d+)\)", tipo)
    if m:
        tipo, largo = "varchar", m.group(1)
    m = re.fullmatch(r"character\((\d+)\)", tipo)
    if m:
        tipo, largo = "char", m.group(1)
    m = re.fullmatch(r"numeric\((\d+),(\d+)\)", tipo)
    if m:
        tipo, prec, esc = "numeric", m.group(1), m.group(2)
    tipo = {"timestamp without time zone": "timestamp", "character varying": "varchar"}.get(tipo, tipo)
    return {"nombre": c["col"], "tipo": tipo, "largo": largo, "prec": prec, "esc": esc,
            "nn": c["nn"], "pk": c["pk"]}


def tabla(esquema, nombre, nota=""):
    t = esquema[nombre]
    return {"nombre": nombre, "nota": nota, "cols": [columna(c) for c in t["cols"]]}


def fks(esquema, nombres):
    res = []
    for n in nombres:
        for fk in esquema[n].get("fks") or []:
            if fk["ref"] in nombres:
                res.append({"de": n, "a": fk["ref"], "cols": fk["cols"]})
    return res


LP = cargar("nodo1_lapaz")
SC = cargar("nodo2_santacruz")

GLOBAL = ["productos_catalogo", "clientes_datos_generales", "clientes_financiero", "ventas",
          "detalle_venta", "almacenes", "inventario"]
REGIONAL = list(SC)
CENTRAL = list(LP)

paquetes = [
    {
        "nombre": "1. Modelo logico - Esquema global",
        "diagrama": "Esquema global de la base de datos distribuida",
        "imagen": "01_esquema_global.png",
        "tipo": "tablas",
        "tablas": [tabla(LP, n) for n in GLOBAL],
        "fks": fks(LP, GLOBAL) + [{"de": "clientes_financiero", "a": "clientes_datos_generales",
                                   "cols": ["id_cliente"], "uno_a_uno": True}],
        "notas": [
            "Esquema global: 7 relaciones. CLIENTES se divide verticalmente en "
            "CLIENTES_DATOS_GENERALES (FC1, en cada nodo) y CLIENTES_FINANCIERO (FC2, solo La Paz): "
            "CLIENTES = FC1 JOIN FC2 por id_cliente."
        ],
    },
    {
        "nombre": "2. Modelo fisico - Nodo central La Paz",
        "diagrama": "Modelo fisico PostgreSQL 16 - Nodo 1 La Paz (central)",
        "imagen": "02_fisico_lapaz.png",
        "tipo": "tablas",
        "tablas": [tabla(LP, n) for n in CENTRAL],
        "fks": fks(LP, CENTRAL),
        "notas": [
            "Nodo 1 - La Paz (central): fragmentos FV1, FC1-LP y FC2 (clientes_financiero), catalogo "
            "MAESTRO (publicacion pub_catalogo), bitacora del coordinador 2PC, registro de trabajadores "
            "y auditoria (accesos).\n"
            "Vistas distribuidas (postgres_fdw): ventas_nacionales = FV1 U FV2 U ... U FV6, "
            "clientes_completos = FC1 JOIN FC2, inventario_nacional, detalle_venta_nacional."
        ],
    },
    {
        "nombre": "3. Modelo fisico - Nodo regional",
        "diagrama": "Modelo fisico PostgreSQL 16 - Nodo regional (ejemplo: Nodo 2 Santa Cruz)",
        "imagen": "03_fisico_regional.png",
        "tipo": "tablas",
        "tablas": [tabla(SC, n, "Replica de solo lectura (suscripcion al catalogo de La Paz)"
                         if n == "productos_catalogo" else "") for n in REGIONAL],
        "fks": fks(SC, REGIONAL),
        "notas": [
            "Nodos 2 a 6 tienen el mismo esquema; cambia el predicado de fragmentacion (CHECK):\n"
            + ", ".join(n for n in REGIONAL if SC[n].get("chk"))
            + ": CHECK (departamento_id = 'SC') en Santa Cruz.\nTarija: IN ('TJ','CH'); Oruro: IN ('OR','PO'); "
              "Beni: IN ('BE','PA').\n"
              "productos_catalogo: replica total asincrona; un disparador impide modificarla localmente."
        ],
    },
    {
        "nombre": "4. Seguridad y auditoria",
        "diagrama": "Registro de trabajadores y control de acceso (solo La Paz)",
        "imagen": "04_seguridad.png",
        "tipo": "tablas",
        "tablas": [tabla(LP, "trabajadores"), tabla(LP, "accesos"), tabla(LP, "coordinador_2pc_log")],
        "fks": [{"de": "accesos", "a": "trabajadores", "cols": ["usuario"], "logica": True}],
        "funciones": [
            {"nombre": "verificar_acceso", "firma": "(p_usuario, p_clave, p_ips text[], p_equipo, p_accion)", "retorno": "TABLE",
             "nota": "Valida que el trabajador exista, este activo, la clave (crypt/bcrypt) y la IP. "
                     "Siempre registra el intento en accesos.", "usa": ["trabajadores", "accesos"]},
            {"nombre": "registrar_evento", "firma": "(p_usuario, p_ip, p_equipo, p_accion, p_resultado, p_motivo)", "retorno": "void",
             "nota": "Registra en accesos las acciones criticas (cortar nodo, traspaso, venta...).",
             "usa": ["accesos"]},
        ],
        "notas": [
            "Roles: ADMIN, OPERADOR (de un nodo), COORDINADOR (2PC), ANALISTA (lectura). "
            "La clave se guarda cifrada con crypt(clave, gen_salt('bf')) de pgcrypto."
        ],
    },
    {
        "nombre": "5. Despliegue y distribucion de fragmentos",
        "diagrama": "Topologia del SGBDD y asignacion de fragmentos",
        "imagen": "05_despliegue.png",
        "tipo": "despliegue",
        # x, y = esquina superior izquierda (pixeles). Cada nodo lleva debajo una nota con sus fragmentos.
        "nodos": [
            {"id": "OR", "nombre": "Nodo 5 - Oruro (sub-nodo Occidente)", "est": "PostgreSQL 16", "x": 380, "y": 180, "nx": 40, "ny": 180,
             "nota": "FV5: ventas OR, PO\nFC1-5: clientes OR, PO\nAlmacenes e inventario OR, PO\nReplica del catalogo"},
            {"id": "CO", "nombre": "Coordinador 2PC (Python 3.12 + psycopg)", "est": "contenedor Docker", "x": 1180, "y": 780, "nx": 1520, "ny": 780,
             "nota": "PREPARE TRANSACTION -> votacion\nCOMMIT / ROLLBACK PREPARED\nBitacora en La Paz (presumed abort)"},
            {"id": "SC", "nombre": "Nodo 2 - Santa Cruz", "est": "PostgreSQL 16", "x": 1180, "y": 180, "nx": 1520, "ny": 180,
             "nota": "FV2: ventas SC\nFC1-2: clientes SC\nAlmacenes e inventario SC\nReplica del catalogo"},
            {"id": "CB", "nombre": "Nodo 3 - Cochabamba", "est": "PostgreSQL 16", "x": 380, "y": 480, "nx": 40, "ny": 480,
             "nota": "FV3: ventas CB\nFC1-3: clientes CB\nAlmacenes e inventario CB\nReplica del catalogo"},
            {"id": "LP", "nombre": "Nodo 1 - La Paz (central)", "est": "PostgreSQL 16", "x": 780, "y": 480, "nx": 780, "ny": 170,
             "nota": "FV1: ventas LP / FC1-1 y FC2 (financiero)\nCatalogo MAESTRO (pub_catalogo)\n"
                     "Vistas distribuidas (postgres_fdw)\nBitacora 2PC, trabajadores, accesos"},
            {"id": "BE", "nombre": "Nodo 6 - Beni (sub-nodo Oriente)", "est": "PostgreSQL 16", "x": 1180, "y": 480, "nx": 1520, "ny": 480,
             "nota": "FV6: ventas BE, PA\nFC1-6: clientes BE, PA\nAlmacenes e inventario BE, PA\nReplica del catalogo"},
            {"id": "TJ", "nombre": "Nodo 4 - Tarija (sub-nodo Sur)", "est": "PostgreSQL 16", "x": 380, "y": 780, "nx": 40, "ny": 780,
             "nota": "FV4: ventas TJ, CH\nFC1-4: clientes TJ, CH\nAlmacenes e inventario TJ, CH\nReplica del catalogo"},
            {"id": "PW", "nombre": "Panel web de monitoreo (:8080)", "est": "contenedor Docker", "x": 780, "y": 1080, "nx": 1120, "ny": 1080,
             "nota": "Estado de los 6 nodos cada 2 s\nActividad en vivo y conexiones\nLogin contra trabajadores (La Paz)\n"
                     "Simulacion de caidas (API de Docker)"},
            {"id": "ET", "nombre": "Estaciones de trabajo", "est": "VS Code / demo.ps1 / navegador", "x": 380, "y": 1080, "nx": 40, "ny": 1080,
             "nota": "Integrantes conectados por VPN\nSQLTools, pgAdmin o DBeaver\nPuertos 5431-5436 (nodos)"},
        ],
        "enlaces": [
            {"de": "LP", "a": "SC", "texto": "replicacion + fdw"},
            {"de": "LP", "a": "CB", "texto": "replicacion + fdw"},
            {"de": "LP", "a": "TJ", "texto": "replicacion + fdw"},
            {"de": "LP", "a": "OR", "texto": "replicacion + fdw"},
            {"de": "LP", "a": "BE", "texto": "replicacion + fdw"},
            {"de": "CO", "a": "LP", "texto": "bitacora 2PC", "dep": True},
                        {"de": "CO", "a": "BE", "texto": "2PC (origen y destino)", "dep": True},
            {"de": "PW", "a": "LP", "texto": "login y monitoreo", "dep": True},
            {"de": "ET", "a": "PW", "texto": "HTTP", "dep": True},
                    ],
        "notas": ["Red bolivia_red (Docker) o VPN en modo red. Cada nodo es un servidor PostgreSQL 16 "
                  "independiente: no comparten memoria ni disco y se comunican solo por la red."],
    },
]

with open(os.path.join(AQUI, "especificacion.json"), "w", encoding="utf-8") as f:
    json.dump({"paquetes": paquetes}, f, ensure_ascii=False, indent=1)
print("especificacion.json generada:", ", ".join(p["imagen"] for p in paquetes))
