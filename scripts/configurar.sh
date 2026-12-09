#!/bin/bash
# =====================================================================
#  CONFIGURADOR: se ejecuta una sola vez cuando los 6 nodos estan listos.
#   0) Espera a que los 6 nodos respondan
#   1) Suscribe los nodos 2-6 al catalogo de La Paz (replicacion)
#   2) Espera a que el catalogo llegue a todos los nodos
#   3) Carga datos de prueba en cada nodo (50.000 ventas en total)
#   4) Conecta La Paz con los demas nodos (postgres_fdw) y crea vistas
#   5) Carga el fragmento financiero de clientes en La Paz
#
#  Direcciones de los nodos:
#   - En UNA PC: nombre del contenedor y puerto 5432 (valores por defecto).
#   - En MODO RED (varias computadoras): demo.ps1 pasa
#       H1..H6 / P1..P6   -> IP y puerto de cada nodo vistos desde esta PC
#       SH2..SH6 / SP2..SP6 -> IP y puerto de La Paz vistos desde cada nodo
#                            (los usa la suscripcion de replicacion)
# =====================================================================
set -e

CENTRAL=nodo1_lapaz
NODOS=(nodo1_lapaz nodo2_santacruz nodo3_cochabamba nodo4_tarija nodo5_oruro nodo6_beni)
REMOTOS=(nodo2_santacruz nodo3_cochabamba nodo4_tarija nodo5_oruro nodo6_beni)

declare -A HOST PORT SUBHOST SUBPORT
for i in 1 2 3 4 5 6; do
  n=${NODOS[$((i - 1))]}
  h="H$i"; p="P$i"; sh="SH$i"; sp="SP$i"
  HOST[$n]=${!h:-$n}
  PORT[$n]=${!p:-5432}
  SUBHOST[$n]=${!sh:-$CENTRAL}
  SUBPORT[$n]=${!sp:-5432}
done

ejecutar() {   # ejecutar <nodo> [opciones psql...]
  local n=$1; shift
  psql -h "${HOST[$n]}" -p "${PORT[$n]}" -v ON_ERROR_STOP=1 -q "$@"
}
consultar() {  # consultar <nodo> "<sql>"  -> devuelve el valor
  psql -h "${HOST[$1]}" -p "${PORT[$1]}" -tAc "$2"
}

echo "=========================================================="
echo " 0) Comprobando que los 6 nodos responden"
echo "=========================================================="
for n in "${NODOS[@]}"; do
  for i in $(seq 1 60); do
    pg_isready -q -h "${HOST[$n]}" -p "${PORT[$n]}" && break
    sleep 2
  done
  pg_isready -q -h "${HOST[$n]}" -p "${PORT[$n]}" \
    || { echo "ERROR: $n no responde en ${HOST[$n]}:${PORT[$n]}"; exit 1; }
  echo "   $n en linea (${HOST[$n]}:${PORT[$n]})"
done

YA=$(consultar $CENTRAL "SELECT 1 FROM configuracion_global WHERE clave='configurado'")
if [ "$YA" = "1" ]; then
  echo "El sistema ya estaba configurado. Nada que hacer."
  exit 0
fi

echo "=========================================================="
echo " 1) Replicacion del catalogo: La Paz -> nodos 2..6"
echo "=========================================================="
for n in "${REMOTOS[@]}"; do
  EXISTE=$(consultar "$n" "SELECT 1 FROM pg_subscription WHERE subname='sub_catalogo_$n'")
  if [ "$EXISTE" != "1" ]; then
    PGOPTIONS="-c client_min_messages=warning" ejecutar "$n" -c \
      "CREATE SUBSCRIPTION sub_catalogo_$n
         CONNECTION 'host=${SUBHOST[$n]} port=${SUBPORT[$n]} dbname=bolivia user=postgres password=$PGPASSWORD'
         PUBLICATION pub_catalogo;"
  fi
  echo "   $n suscrito a pub_catalogo (La Paz en ${SUBHOST[$n]}:${SUBPORT[$n]})"
done

echo "=========================================================="
echo " 2) Esperando sincronizacion inicial del catalogo..."
echo "=========================================================="
for n in "${REMOTOS[@]}"; do
  for i in $(seq 1 60); do
    C=$(consultar "$n" "SELECT count(*) FROM productos_catalogo")
    [ "$C" = "200" ] && break
    sleep 2
  done
  echo "   $n: $C productos"
  [ "$C" = "200" ] || { echo "ERROR: el catalogo no llego a $n"; exit 1; }
done

echo "=========================================================="
echo " 3) Cargando datos de prueba en cada nodo"
echo "=========================================================="
for n in "${NODOS[@]}"; do
  echo " -> $n"
  ejecutar "$n" -f /scripts/03_datos_prueba.sql
done

echo "=========================================================="
echo " 4) Transparencia: postgres_fdw + vistas distribuidas en La Paz"
echo "=========================================================="
# Direcciones de los nodos 2..6 para postgres_fdw. El configurador corre en la
# misma PC que La Paz, asi que sirven las mismas direcciones: nombre del
# contenedor si el nodo esta en esta PC, o IP y puerto si esta en otra.
FDW=()
for i in 2 3 4 5 6; do
  n=${NODOS[$((i - 1))]}
  FDW+=(-v "h$i=${HOST[$n]}" -v "p$i=${PORT[$n]}")
done
ejecutar $CENTRAL -v pg_password="$PGPASSWORD" "${FDW[@]}" -f /scripts/04_fdw_vistas.sql

echo "=========================================================="
echo " 5) Fragmento financiero de clientes (solo La Paz)"
echo "=========================================================="
ejecutar $CENTRAL -f /scripts/05_clientes_financiero.sql

ejecutar $CENTRAL -c "INSERT INTO configuracion_global VALUES ('configurado','si')"

echo "=========================================================="
echo " RESUMEN (consultado desde La Paz con la vista distribuida)"
echo "=========================================================="
psql -h "${HOST[$CENTRAL]}" -p "${PORT[$CENTRAL]}" -c "SELECT nodo_origen, count(*) AS ventas, sum(total_bs) AS total_bs
                     FROM ventas_nacionales GROUP BY nodo_origen ORDER BY nodo_origen;"
psql -h "${HOST[$CENTRAL]}" -p "${PORT[$CENTRAL]}" -c "SELECT count(*) AS total_ventas_nacionales FROM ventas_nacionales;"
echo "SISTEMA DISTRIBUIDO LISTO."
