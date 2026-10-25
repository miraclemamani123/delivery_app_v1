-- assets/db/migrations/v2.sql
--
-- Migración de la versión 1 a la 2 del esquema:
-- - nuevo estado de pedido "listo" (esperando repartidor),
-- - nuevas reglas de cambio de estado (ya no se cancela un pedido recogido),
-- - tabla order_status_history (historial con hora de cada cambio).
--
-- SQLite no permite cambiar un CHECK, así que la tabla orders se reconstruye:
-- se crea orders_v2, se copian los datos, se borra orders y se renombra.
-- La app ejecuta este script con las llaves foráneas desactivadas (si no, al
-- borrar orders se borrarían en cascada el detalle y los pagos) y dentro de
-- una transacción: si algo falla, la base queda como estaba.
-- Las definiciones son copia de schema.sql (versión 2).

CREATE TABLE orders_v2 (
  id                    INTEGER PRIMARY KEY AUTOINCREMENT CHECK (id >= 1000),
  customer_user_id      INTEGER NOT NULL REFERENCES users (id) ON DELETE RESTRICT,
  -- Un pedido pertenece a UN solo negocio.
  business_id           INTEGER NOT NULL REFERENCES businesses (id) ON DELETE RESTRICT,
  -- Sin asignar mientras se prepara; se asigna cuando el negocio lo marca "listo".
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
  CHECK (total_cents = subtotal_cents + delivery_fee_cents),
  -- Desde "listo" (esperando repartidor) en adelante, alguien tiene que llevarlo.
  CHECK (courier_id IS NOT NULL OR status IN ('en_preparacion', 'cancelado'))
);

INSERT INTO orders_v2 (id, customer_user_id, business_id, courier_id, business_name, status,
                       delivery_address, delivery_reference, subtotal_cents, delivery_fee_cents,
                       total_cents, estimated_min_minutes, estimated_max_minutes, created_at)
SELECT id, customer_user_id, business_id, courier_id, business_name, status,
       delivery_address, delivery_reference, subtotal_cents, delivery_fee_cents,
       total_cents, estimated_min_minutes, estimated_max_minutes, created_at
FROM orders;

DROP TABLE orders;

ALTER TABLE orders_v2 RENAME TO orders;

-- Si no había pedidos, el correlativo sigue empezando en 1001.
INSERT INTO sqlite_sequence (name, seq)
SELECT 'orders', 1000 WHERE NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = 'orders');

CREATE INDEX idx_orders_customer ON orders (customer_user_id, created_at DESC);
CREATE INDEX idx_orders_business ON orders (business_id, status);
CREATE INDEX idx_orders_courier ON orders (courier_id) WHERE courier_id IS NOT NULL;

CREATE TABLE order_status_history (
  id         INTEGER PRIMARY KEY,
  order_id   INTEGER NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  status     TEXT NOT NULL
             CHECK (status IN ('en_preparacion', 'listo', 'en_camino', 'entregado', 'cancelado')),
  changed_at TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
             CHECK (changed_at = datetime(changed_at))
);

CREATE INDEX idx_order_status_history_order ON order_status_history (order_id, changed_at);

-- Los pedidos que ya existían empiezan su historial con su estado actual.
INSERT INTO order_status_history (order_id, status, changed_at)
SELECT id, status, created_at FROM orders;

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
                 estimated_min_minutes, estimated_max_minutes, created_at ON orders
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

CREATE TRIGGER trg_orders_courier_approved
BEFORE UPDATE OF courier_id ON orders
WHEN NEW.courier_id IS NOT NULL AND NEW.courier_id IS NOT OLD.courier_id
 AND (SELECT status FROM couriers WHERE id = NEW.courier_id) IS NOT 'aprobado'
BEGIN
  SELECT RAISE(ABORT, 'Solo se puede asignar un repartidor aprobado');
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
