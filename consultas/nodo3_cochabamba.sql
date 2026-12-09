-- =====================================================================
--  NODO 3 - COCHABAMBA   (puerto 5433)
--  Como usar en VS Code (extension SQLTools):
--   1) Barra izquierda -> icono de SQLTools (cilindro) -> clic en "Nodo 3 - Cochabamba" para conectar
--   2) En este archivo, pon el cursor en una consulta y presiona Ctrl+E Ctrl+E
--      (o selecciona varias lineas y clic derecho -> "Run Selected Query")
--   3) Si pregunta la conexion, elige "Nodo 3 - Cochabamba"
--  Las modificaciones aparecen en la pagina web (http://localhost:8080) en unos segundos.
--  MODO RED: si el nodo esta en otra laptop, cambia "localhost" por su IP en .vscode/settings.json
-- =====================================================================

-- ---------- Consultas de lectura ----------
-- Cuantas ventas tiene este nodo, por departamento
SELECT departamento_id, count(*) AS ventas, sum(total_bs) AS total_bs FROM ventas GROUP BY 1 ORDER BY 1;

-- Las 10 ventas mas recientes de este nodo
SELECT v.id_venta, v.fecha_hora, v.departamento_id, c.razon_social, v.total_bs
FROM ventas v JOIN clientes_datos_generales c USING (id_cliente)
ORDER BY v.fecha_hora DESC LIMIT 10;

-- Stock de los productos con menos inventario en este nodo
SELECT a.nombre_almacen, p.nombre, i.stock_actual, i.stock_minimo
FROM inventario i JOIN almacenes a USING (id_almacen) JOIN productos_catalogo p USING (id_producto)
ORDER BY i.stock_actual LIMIT 10;

-- Precio de un producto en la copia del catalogo de este nodo (replicado desde La Paz)
SELECT id_producto, nombre, precio_unitario FROM productos_catalogo WHERE id_producto = 10;

-- ---------- Modificaciones (aparecen en la pagina web en "Actividad en vivo") ----------
-- Registrar una venta: (cliente de este nodo, producto, cantidad)
SELECT registrar_venta((SELECT id_cliente FROM clientes_datos_generales ORDER BY random() LIMIT 1), 10, 2) AS id_venta_nueva;

-- Reponer stock de un producto en el almacen de este nodo
UPDATE inventario SET stock_actual = stock_actual + 20
WHERE id_producto = 10 AND id_almacen = (SELECT min(id_almacen) FROM almacenes);

-- Registrar un cliente nuevo de este departamento
INSERT INTO clientes_datos_generales (nit_ci, razon_social, telefono, direccion, departamento_id)
VALUES ('9988776', 'Cliente de prueba VS Code', '70000000', 'Calle Demo 123', 'CB');
