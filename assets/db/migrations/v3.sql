-- assets/db/migrations/v3.sql
--
-- Migración de la versión 2 a la 3 del esquema: ubicaciones para el mapa.
-- - businesses.latitude / longitude: dónde está el negocio.
-- - orders.delivery_latitude / delivery_longitude: dónde entregar.
-- Las columnas son opcionales, así que basta con ALTER TABLE ADD COLUMN (no
-- hay que reconstruir tablas). Las definiciones son copia de schema.sql.

ALTER TABLE businesses ADD COLUMN latitude REAL CHECK (latitude BETWEEN -90 AND 90);
ALTER TABLE businesses ADD COLUMN longitude REAL CHECK (longitude BETWEEN -180 AND 180
                                   AND ((latitude IS NULL) = (longitude IS NULL)));

ALTER TABLE orders ADD COLUMN delivery_latitude REAL CHECK (delivery_latitude BETWEEN -90 AND 90);
ALTER TABLE orders ADD COLUMN delivery_longitude REAL CHECK (delivery_longitude BETWEEN -180 AND 180
                                    AND ((delivery_latitude IS NULL) = (delivery_longitude IS NULL)));

-- Los datos de ejemplo reciben sus ubicaciones (aproximadas, de
-- lib/data/mock_data.dart). Los negocios o pedidos creados por usuarios
-- quedan sin ubicación: el mapa usa el centro de Quillabamba.
UPDATE businesses SET latitude = -12.8629, longitude = -72.6919 WHERE name = 'Restaurante El Fogón Quillabambino';
UPDATE businesses SET latitude = -12.8662, longitude = -72.6898 WHERE name = 'Panadería Selva Dorada';
UPDATE businesses SET latitude = -12.8607, longitude = -72.6945 WHERE name = 'Frutería La Quillabambina';
UPDATE businesses SET latitude = -12.8648, longitude = -72.6941 WHERE name = 'Farmacia San Martín';
UPDATE businesses SET latitude = -12.8618, longitude = -72.6902 WHERE name = 'Juguería La Cocona Feliz';

-- La ubicación de entrega tampoco cambia después de confirmar el pedido:
-- se vuelve a crear el trigger con las columnas nuevas. Antes de eso se
-- ubican los pedidos de ejemplo (dirección de ejemplo).
DROP TRIGGER trg_orders_fixed_data;

UPDATE orders SET delivery_latitude = -12.8641, delivery_longitude = -72.6908
WHERE delivery_address = 'Jr. Espinar 312, Quillabamba';

CREATE TRIGGER trg_orders_fixed_data
BEFORE UPDATE OF customer_user_id, business_id, business_name, delivery_address,
                 delivery_reference, subtotal_cents, delivery_fee_cents, total_cents,
                 estimated_min_minutes, estimated_max_minutes, created_at,
                 delivery_latitude, delivery_longitude ON orders
BEGIN
  SELECT RAISE(ABORT, 'Los datos de un pedido confirmado no se modifican');
END;
