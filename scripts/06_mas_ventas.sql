-- =====================================================================
--  AMPLIACION: carga :n ventas NUEVAS en el nodo donde se ejecuta.
--  Uso: .\demo.ps1 mas-ventas santacruz 100000
--  Usa las secuencias del nodo (rango propio), asi que no choca con
--  los datos existentes ni con los de otros nodos.
-- =====================================================================
SELECT nodo_id AS nodo, id_base AS base, 400 * cardinality(departamentos) AS nc
FROM nodo_info \gset

CREATE TEMP TABLE nuevas (id_venta bigint PRIMARY KEY);

WITH ins AS (
    INSERT INTO ventas (fecha_hora, departamento_id, id_cliente, id_empleado)
    SELECT now() - random() * interval '30 days',
           c.departamento_id, c.id_cliente, :nodo * 100 + 1 + g % 25
    FROM generate_series(1, :n) AS g
    JOIN clientes_datos_generales c ON c.id_cliente = :base + 1 + (g * 7919) % :nc
    RETURNING id_venta
)
INSERT INTO nuevas SELECT id_venta FROM ins;

INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_aplicado, subtotal)
SELECT n.id_venta, p.id_producto, q.cantidad, p.precio_unitario, q.cantidad * p.precio_unitario
FROM nuevas n
CROSS JOIN LATERAL generate_series(1, 1 + (n.id_venta % 3)::int) AS k
JOIN productos_catalogo p ON p.id_producto = 1 + ((n.id_venta * 7 + k * 53) % 200)
CROSS JOIN LATERAL (SELECT 1 + ((n.id_venta + k) % 6)::int AS cantidad) AS q;

UPDATE ventas v SET total_bs = s.total
FROM (SELECT d.id_venta, sum(d.subtotal) AS total
        FROM detalle_venta d JOIN nuevas n USING (id_venta)
       GROUP BY d.id_venta) s
WHERE v.id_venta = s.id_venta;

ANALYZE ventas;
ANALYZE detalle_venta;

SELECT (SELECT count(*) FROM nuevas) AS ventas_agregadas,
       (SELECT count(*) FROM ventas)  AS ventas_en_este_nodo;
