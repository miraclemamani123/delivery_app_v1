-- assets/db/migrations/v4.sql
--
-- Migración de la versión 3 a la 4 del esquema:
-- - cola de pedidos: un pedido "listo" puede esperar sin repartidor,
-- - couriers.available (botón "Disponible" del repartidor),
-- - tope de 2 pedidos a la vez por repartidor (trigger de asignación),
-- - tabla refunds (reembolso simulado al cancelar un pedido pagado con
--   Yape/Plin o tarjeta).
--
-- SQLite no permite cambiar un CHECK, así que la tabla orders se reconstruye
-- como en v2.sql: se crea orders_v4, se copian los datos, se borra orders y
-- se renombra. La app ejecuta este script con las llaves foráneas
-- desactivadas y dentro de una transacción: si algo falla, la base queda
-- como estaba. Al borrar orders se borran también sus triggers, que se
-- vuelven a crear abajo. Las definiciones son copia de schema.sql (versión 4).

CREATE TABLE orders_v4 (
  id                    INTEGER PRIMARY KEY AUTOINCREMENT CHECK (id >= 1000),
  customer_user_id      INTEGER NOT NULL REFERENCES users (id) ON DELETE RESTRICT,
  -- Un pedido pertenece a UN solo negocio.
  business_id           INTEGER NOT NULL REFERENCES businesses (id) ON DELETE RESTRICT,
  -- Sin asignar mientras se prepara; se asigna cuando el negocio lo marca
  -- "listo". Si todos los repartidores están ocupados, el pedido listo espera
  -- en cola sin repartidor y se le asigna al primero que se libere.
  courier_id            INTEGER REFERENCES couriers (id) ON DELETE RESTRICT,
  -- Copia del nombre al momento de la compra (el historial no cambia si el
  -- negocio se renombra).
  business_name         TEXT NOT NULL,
  status                TEXT NOT NULL DEFAULT 'en_preparacion'
                        CHECK (status IN ('en_preparacion', 'listo', 'en_camino', 'entregado', 'cancelado')),
  delivery_address      TEXT NOT NULL CHECK (length(trim(delivery_address)) > 0),
  delivery_reference    TEXT NOT NULL CHECK (length(trim(delivery_reference)) > 0),
  subtotal_cents        INTEGER NOT NULL CHECK (subtotal_cents > 0),
  delivery_fee_cents    INTEGER NOT NULL CHECK (delivery_fee_cents >= 0),
  total_cents           INTEGER NOT NULL,
  estimated_min_minutes INTEGER NOT NULL CHECK (estimated_min_minutes > 0),
  estimated_max_minutes INTEGER NOT NULL CHECK (estimated_max_minutes >= estimated_min_minutes),
  created_at            TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
                        CHECK (created_at = datetime(created_at)),
  -- Punto de entrega que marcó el cliente en el mapa (opcional en pedidos
  -- antiguos). Las dos coordenadas van juntas.
  delivery_latitude     REAL CHECK (delivery_latitude BETWEEN -90 AND 90),
  delivery_longitude    REAL CHECK (delivery_longitude BETWEEN -180 AND 180
                                    AND ((delivery_latitude IS NULL) = (delivery_longitude IS NULL))),
  CHECK (total_cents = subtotal_cents + delivery_fee_cents),
  -- Recogido o entregado, alguien lo llevó. "Listo" sin repartidor = en cola.
  CHECK (courier_id IS NOT NULL OR status IN ('en_preparacion', 'listo', 'cancelado'))
);

INSERT INTO orders_v4 (id, customer_user_id, business_id, courier_id, business_name, status,
                       delivery_address, delivery_reference, subtotal_cents, delivery_fee_cents,
                       total_cents, estimated_min_minutes, estimated_max_minutes, created_at,
                       delivery_latitude, delivery_longitude)
SELECT id, customer_user_id, business_id, courier_id, business_name, status,
       delivery_address, delivery_reference, subtotal_cents, delivery_fee_cents,
       total_cents, estimated_min_minutes, estimated_max_minutes, created_at,
       delivery_latitude, delivery_longitude
FROM orders;

DROP TABLE orders;

ALTER TABLE orders_v4 RENAME TO orders;

-- Si no había pedidos, el correlativo sigue empezando en 1001.
INSERT INTO sqlite_sequence (name, seq)
SELECT 'orders', 1000 WHERE NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = 'orders');

CREATE INDEX idx_orders_customer ON orders (customer_user_id, created_at DESC);
CREATE INDEX idx_orders_business ON orders (business_id, status);
CREATE INDEX idx_orders_courier ON orders (courier_id) WHERE courier_id IS NOT NULL;

-- Los repartidores que ya existían quedan disponibles.
ALTER TABLE couriers ADD COLUMN available INTEGER NOT NULL DEFAULT 1 CHECK (available IN (0, 1));

CREATE TABLE refunds (
  id           INTEGER PRIMARY KEY,
  order_id     INTEGER NOT NULL UNIQUE REFERENCES orders (id) ON DELETE CASCADE,
  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
  refunded_at  TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
               CHECK (refunded_at = datetime(refunded_at))
);

-- Los pedidos que ya estaban cancelados y se pagaron con Yape/Plin o tarjeta
-- reciben su reembolso, con la hora en que se cancelaron.
INSERT INTO refunds (order_id, amount_cents, refunded_at)
SELECT p.order_id, p.amount_cents,
       COALESCE((SELECT MAX(h.changed_at) FROM order_status_history h
                 WHERE h.order_id = o.id AND h.status = 'cancelado'), o.created_at)
FROM orders o
JOIN payments p ON p.order_id = o.id
WHERE o.status = 'cancelado' AND p.method <> 'efectivo';

-- ---------- Triggers de orders (se borraron con la tabla anterior) ----------

CREATE TRIGGER trg_orders_insert_rules
BEFORE INSERT ON orders
BEGIN
  SELECT RAISE(ABORT, 'Este negocio no está disponible para pedidos')
  WHERE (SELECT status FROM businesses WHERE id = NEW.business_id) IS NOT 'aprobado';

  SELECT RAISE(ABORT, 'El nombre del negocio no coincide con el registrado')
  WHERE NEW.business_name IS NOT (SELECT name FROM businesses WHERE id = NEW.business_id);

  SELECT RAISE(ABORT, 'El costo de envío no coincide con el del negocio')
  WHERE NEW.delivery_fee_cents IS NOT
        (SELECT delivery_fee_cents FROM businesses WHERE id = NEW.business_id);

  SELECT RAISE(ABORT, 'Un pedido nuevo empieza en preparación')
  WHERE NEW.status IS NOT 'en_preparacion';
END;

CREATE TRIGGER trg_orders_fixed_data
BEFORE UPDATE OF customer_user_id, business_id, business_name, delivery_address,
                 delivery_reference, subtotal_cents, delivery_fee_cents, total_cents,
                 estimated_min_minutes, estimated_max_minutes, created_at,
                 delivery_latitude, delivery_longitude ON orders
BEGIN
  SELECT RAISE(ABORT, 'Los datos de un pedido confirmado no se modifican');
END;

CREATE TRIGGER trg_orders_status_change
BEFORE UPDATE OF status ON orders
WHEN NEW.status IS NOT OLD.status
 AND NOT ((OLD.status = 'en_preparacion' AND NEW.status IN ('listo', 'cancelado'))
       OR (OLD.status = 'listo' AND NEW.status IN ('en_camino', 'cancelado'))
       OR (OLD.status = 'en_camino' AND NEW.status = 'entregado'))
BEGIN
  SELECT RAISE(ABORT, 'Cambio de estado no permitido para este pedido');
END;

CREATE TRIGGER trg_orders_courier_assign
BEFORE UPDATE OF courier_id ON orders
WHEN NEW.courier_id IS NOT OLD.courier_id
BEGIN
  SELECT RAISE(ABORT, 'Un pedido asignado no cambia de repartidor')
  WHERE OLD.courier_id IS NOT NULL;

  SELECT RAISE(ABORT, 'Solo se asigna repartidor a un pedido listo para recoger')
  WHERE NEW.status IS NOT 'listo';

  SELECT RAISE(ABORT, 'Solo se puede asignar un repartidor aprobado')
  WHERE (SELECT status FROM couriers WHERE id = NEW.courier_id) IS NOT 'aprobado';

  SELECT RAISE(ABORT, 'El repartidor no está disponible')
  WHERE (SELECT available FROM couriers WHERE id = NEW.courier_id) IS NOT 1;

  SELECT RAISE(ABORT, 'El repartidor ya lleva el máximo de pedidos a la vez')
  WHERE (SELECT COUNT(*) FROM orders
         WHERE courier_id = NEW.courier_id AND id <> NEW.id
           AND status IN ('listo', 'en_camino')) >= 2;
END;

CREATE TRIGGER trg_orders_history_insert
AFTER INSERT ON orders
BEGIN
  INSERT INTO order_status_history (order_id, status, changed_at)
  VALUES (NEW.id, NEW.status, NEW.created_at);
END;

CREATE TRIGGER trg_orders_history_update
AFTER UPDATE OF status ON orders
WHEN NEW.status IS NOT OLD.status
BEGIN
  INSERT INTO order_status_history (order_id, status) VALUES (NEW.id, NEW.status);
END;

-- ---------- Reembolsos ----------

CREATE TRIGGER trg_orders_refund
AFTER UPDATE OF status ON orders
WHEN NEW.status = 'cancelado' AND OLD.status IS NOT 'cancelado'
BEGIN
  INSERT INTO refunds (order_id, amount_cents)
  SELECT order_id, amount_cents FROM payments
  WHERE order_id = NEW.id AND method <> 'efectivo';
END;

CREATE TRIGGER trg_refunds_insert_rules
BEFORE INSERT ON refunds
BEGIN
  SELECT RAISE(ABORT, 'Solo se reembolsa un pedido cancelado')
  WHERE (SELECT status FROM orders WHERE id = NEW.order_id) IS NOT 'cancelado';

  SELECT RAISE(ABORT, 'Un pago en efectivo no se reembolsa: no se cobró nada')
  WHERE (SELECT method FROM payments WHERE order_id = NEW.order_id) IS NOT 'yape_plin'
    AND (SELECT method FROM payments WHERE order_id = NEW.order_id) IS NOT 'tarjeta';

  SELECT RAISE(ABORT, 'El reembolso debe ser por el monto pagado')
  WHERE NEW.amount_cents IS NOT (SELECT amount_cents FROM payments WHERE order_id = NEW.order_id);
END;

CREATE TRIGGER trg_refunds_fixed
BEFORE UPDATE OF order_id, amount_cents ON refunds
BEGIN
  SELECT RAISE(ABORT, 'Un reembolso registrado no se modifica');
END;
