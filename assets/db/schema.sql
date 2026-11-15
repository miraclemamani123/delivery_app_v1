-- assets/db/schema.sql
--
-- Esquema de la base de datos de QuillaExpress (SQLite).
--
-- Convenciones:
-- - Montos en céntimos (INTEGER): S/ 18.50 se guarda como 1850. Así no hay
--   errores de redondeo de los números decimales.
-- - Fechas como texto ISO: 'AAAA-MM-DD' o 'AAAA-MM-DD HH:MM:SS'.
-- - Estados con CHECK, porque SQLite no tiene ENUM.
-- - Los triggers rechazan datos inválidos con RAISE(ABORT, 'mensaje'); la app
--   muestra ese mensaje al usuario.
-- - El tope de 10 unidades por pedido y el de 2 pedidos a la vez por
--   repartidor también están en lib/core/constants/app_limits.dart
--   (AppLimits.maxPerOrder y AppLimits.maxActiveOrdersPerCourier). Si
--   cambian, hay que cambiarlos en los dos lugares.
--
-- PRAGMA foreign_keys se activa en cada conexión (la app lo hace al abrir la
-- base); aquí se repite para cuando el script se prueba a mano.

PRAGMA foreign_keys = ON;

-- ===================================================================
-- Usuarios
-- ===================================================================

CREATE TABLE users (
  id            INTEGER PRIMARY KEY,
  name          TEXT NOT NULL CHECK (length(trim(name)) > 0),
  -- Se guarda en minúsculas y sin espacios: así UNIQUE no deja repetir
  -- "Ana@x.test" y "ana@x.test".
  email         TEXT NOT NULL UNIQUE
                CHECK (email = lower(trim(email)) AND email LIKE '_%@_%._%'),
  phone         TEXT NOT NULL
                CHECK (phone GLOB '9[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
  role          TEXT NOT NULL DEFAULT 'cliente'
                CHECK (role IN ('cliente', 'negocio', 'repartidor', 'superadmin')),
  -- Nunca la clave: solo su hash PBKDF2-SHA256 (hexadecimal), una sal
  -- aleatoria y las iteraciones usadas (permite subirlas sin romper claves viejas).
  password_hash TEXT NOT NULL
                CHECK (length(password_hash) = 64 AND password_hash NOT GLOB '*[^0-9a-f]*'),
  password_salt TEXT NOT NULL
                CHECK (length(password_salt) = 32 AND password_salt NOT GLOB '*[^0-9a-f]*'),
  password_iterations INTEGER NOT NULL CHECK (password_iterations > 0),
  created_at    TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
                CHECK (created_at = datetime(created_at))
);

-- Solo puede existir un super admin (la cuenta fija de los datos de ejemplo).
CREATE UNIQUE INDEX ux_users_single_superadmin ON users (role) WHERE role = 'superadmin';

-- ===================================================================
-- Negocios y su catálogo
-- ===================================================================

CREATE TABLE categories (
  id   INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0)
);

-- Cada fila es a la vez el negocio y su solicitud: nace 'pendiente' y el
-- super admin la aprueba o la rechaza. Solo los 'aprobado' salen en el Home.
CREATE TABLE businesses (
  id                   INTEGER PRIMARY KEY,
  owner_user_id        INTEGER NOT NULL UNIQUE REFERENCES users (id) ON DELETE RESTRICT,
  category_id          INTEGER NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
  name                 TEXT NOT NULL CHECK (length(trim(name)) >= 3),
  description          TEXT NOT NULL CHECK (length(trim(description)) >= 10),
  address              TEXT NOT NULL CHECK (length(trim(address)) > 0),
  phone                TEXT NOT NULL
                       CHECK (phone GLOB '9[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
  -- Opcional: 11 dígitos que empiezan con 10 o 20.
  ruc                  TEXT UNIQUE
                       CHECK (ruc IS NULL OR ruc GLOB '[12]0[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
  logo_url             TEXT,
  delivery_min_minutes INTEGER NOT NULL CHECK (delivery_min_minutes > 0),
  delivery_max_minutes INTEGER NOT NULL CHECK (delivery_max_minutes >= delivery_min_minutes),
  delivery_fee_cents   INTEGER NOT NULL CHECK (delivery_fee_cents >= 0),
  -- 0 = "Nuevo" (todavía sin calificaciones).
  rating               REAL NOT NULL DEFAULT 0 CHECK (rating = 0 OR rating BETWEEN 1 AND 5),
  status               TEXT NOT NULL DEFAULT 'pendiente'
                       CHECK (status IN ('pendiente', 'aprobado', 'rechazado', 'suspendido')),
  rejection_reason     TEXT,
  applied_at           TEXT NOT NULL DEFAULT (date('now', 'localtime'))
                       CHECK (applied_at = date(applied_at)),
  -- Ubicación en el mapa (opcional). Las dos coordenadas van juntas.
  latitude             REAL CHECK (latitude BETWEEN -90 AND 90),
  longitude            REAL CHECK (longitude BETWEEN -180 AND 180
                                   AND ((latitude IS NULL) = (longitude IS NULL))),
  -- Motivo obligatorio si está rechazado, y solo en ese caso.
  CHECK ((status = 'rechazado') =
         (rejection_reason IS NOT NULL AND length(trim(rejection_reason)) > 0))
);

CREATE INDEX idx_businesses_status ON businesses (status);
CREATE INDEX idx_businesses_category ON businesses (category_id);

CREATE TABLE products (
  id            INTEGER PRIMARY KEY,
  business_id   INTEGER NOT NULL REFERENCES businesses (id) ON DELETE CASCADE,
  name          TEXT NOT NULL CHECK (length(trim(name)) > 0),
  description   TEXT NOT NULL,
  price_cents   INTEGER NOT NULL CHECK (price_cents > 0),
  image_url     TEXT,
  -- Regla del docente: máximo propio de cada producto (5 por defecto, igual
  -- que AppLimits.defaultMaxPerProduct), nunca más que el tope del pedido.
  max_per_order INTEGER NOT NULL DEFAULT 5 CHECK (max_per_order BETWEEN 1 AND 10),
  -- También sirve de índice para buscar los productos de un negocio.
  UNIQUE (business_id, name)
);

CREATE TABLE favorites (
  user_id     INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  business_id INTEGER NOT NULL REFERENCES businesses (id) ON DELETE CASCADE,
  created_at  TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  PRIMARY KEY (user_id, business_id)
);

CREATE INDEX idx_favorites_business ON favorites (business_id);

-- ===================================================================
-- Repartidores
-- ===================================================================

-- Igual que businesses: cada fila es el repartidor y su solicitud.
-- Nombre y celular están en users (no se repiten aquí).
CREATE TABLE couriers (
  id               INTEGER PRIMARY KEY,
  user_id          INTEGER NOT NULL UNIQUE REFERENCES users (id) ON DELETE RESTRICT,
  vehicle          TEXT NOT NULL CHECK (vehicle IN ('moto', 'bicicleta', 'a_pie')),
  -- Placa solo para moto (y obligatoria en ese caso). Formato de demostración.
  plate            TEXT UNIQUE
                   CHECK (plate IS NULL OR (plate = upper(plate) AND plate LIKE '__%-__%')),
  status           TEXT NOT NULL DEFAULT 'pendiente'
                   CHECK (status IN ('pendiente', 'aprobado', 'rechazado', 'suspendido')),
  rejection_reason TEXT,
  applied_at       TEXT NOT NULL DEFAULT (date('now', 'localtime'))
                   CHECK (applied_at = date(applied_at)),
  -- Botón "Disponible" del panel: 1 = recibe pedidos nuevos, 0 = no (termina
  -- los que ya tiene).
  available        INTEGER NOT NULL DEFAULT 1 CHECK (available IN (0, 1)),
  CHECK ((vehicle = 'moto') = (plate IS NOT NULL)),
  CHECK ((status = 'rechazado') =
         (rejection_reason IS NOT NULL AND length(trim(rejection_reason)) > 0))
);

CREATE INDEX idx_couriers_status ON couriers (status);

-- ===================================================================
-- Pedidos y pagos
-- ===================================================================

-- El id ES el número correlativo: el pedido 1043 se muestra como "QX-1043".
-- AUTOINCREMENT garantiza que un número nunca se reutilice.
CREATE TABLE orders (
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
  -- Última posición REAL (GPS) del repartidor mientras lleva el pedido, con
  -- su hora. Opcional: sin GPS o sin permiso queda NULL y el cliente ve la
  -- posición estimada. Las tres van juntas.
  courier_latitude      REAL CHECK (courier_latitude BETWEEN -90 AND 90),
  courier_longitude     REAL CHECK (courier_longitude BETWEEN -180 AND 180
                                    AND ((courier_latitude IS NULL) = (courier_longitude IS NULL))),
  courier_location_at   TEXT CHECK (courier_location_at = datetime(courier_location_at)
                                    AND ((courier_latitude IS NULL) = (courier_location_at IS NULL))),
  CHECK (total_cents = subtotal_cents + delivery_fee_cents),
  -- Recogido o entregado, alguien lo llevó. "Listo" sin repartidor = en cola.
  CHECK (courier_id IS NOT NULL OR status IN ('en_preparacion', 'listo', 'cancelado'))
);

-- El primer pedido creado sin id explícito será el 1001.
INSERT INTO sqlite_sequence (name, seq) VALUES ('orders', 1000);

CREATE INDEX idx_orders_customer ON orders (customer_user_id, created_at DESC);
CREATE INDEX idx_orders_business ON orders (business_id, status);
CREATE INDEX idx_orders_courier ON orders (courier_id) WHERE courier_id IS NOT NULL;

-- Detalle del pedido: guarda nombre y precio del producto al momento de la
-- compra. product_id queda NULL si el producto se borra después.
CREATE TABLE order_items (
  id               INTEGER PRIMARY KEY,
  order_id         INTEGER NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  product_id       INTEGER REFERENCES products (id) ON DELETE SET NULL,
  product_name     TEXT NOT NULL CHECK (length(trim(product_name)) > 0),
  unit_price_cents INTEGER NOT NULL CHECK (unit_price_cents > 0),
  quantity         INTEGER NOT NULL CHECK (quantity BETWEEN 1 AND 10),
  -- Un producto aparece una sola vez por pedido (se suma la cantidad).
  -- También sirve de índice para leer el detalle de un pedido.
  UNIQUE (order_id, product_id)
);

CREATE INDEX idx_order_items_product ON order_items (product_id);

-- Un pago por pedido. NUNCA se guardan datos de tarjeta: no existe ninguna
-- columna para número, vencimiento, CVV ni titular.
CREATE TABLE payments (
  id               INTEGER PRIMARY KEY,
  order_id         INTEGER NOT NULL UNIQUE REFERENCES orders (id) ON DELETE CASCADE,
  method           TEXT NOT NULL CHECK (method IN ('efectivo', 'yape_plin', 'tarjeta')),
  amount_cents     INTEGER NOT NULL CHECK (amount_cents > 0),
  -- "Paga con" y vuelto: solo en efectivo, y el vuelto debe cuadrar.
  cash_given_cents INTEGER,
  change_cents     INTEGER,
  paid_at          TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
                   CHECK (paid_at = datetime(paid_at)),
  CHECK (CASE method
           WHEN 'efectivo' THEN cash_given_cents IS NOT NULL
                            AND cash_given_cents >= amount_cents
                            AND change_cents = cash_given_cents - amount_cents
           ELSE cash_given_cents IS NULL AND change_cents IS NULL
         END)
);

-- Reembolso simulado de un pedido cancelado que se pagó con Yape/Plin o
-- tarjeta (en efectivo no se cobró nada). Lo crea el trigger
-- trg_orders_refund al cancelar: la app nunca lo escribe.
CREATE TABLE refunds (
  id           INTEGER PRIMARY KEY,
  order_id     INTEGER NOT NULL UNIQUE REFERENCES orders (id) ON DELETE CASCADE,
  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
  refunded_at  TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
               CHECK (refunded_at = datetime(refunded_at))
);

-- Evidencia de entrega: foto que tomó el repartidor al entregar, dónde y
-- cuándo. Una por pedido entregado. photo_path es relativo a la carpeta de
-- la app (<documentos>/QuillaExpress), porque la ruta absoluta puede cambiar
-- (por ejemplo, en iOS al actualizar la app). Sin cámara se puede entregar
-- sin foto; sin permiso de ubicación, sin coordenadas.
CREATE TABLE delivery_evidence (
  order_id     INTEGER PRIMARY KEY REFERENCES orders (id) ON DELETE CASCADE,
  photo_path   TEXT CHECK (photo_path IS NULL OR length(trim(photo_path)) > 0),
  latitude     REAL CHECK (latitude BETWEEN -90 AND 90),
  longitude    REAL CHECK (longitude BETWEEN -180 AND 180
                           AND ((latitude IS NULL) = (longitude IS NULL))),
  taken_at     TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
               CHECK (taken_at = datetime(taken_at))
);

-- Historial de estados de cada pedido, con su hora. Lo llenan los triggers
-- trg_orders_history_*: la app nunca lo escribe. Sirve para la línea de tiempo.
CREATE TABLE order_status_history (
  id         INTEGER PRIMARY KEY,
  order_id   INTEGER NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  status     TEXT NOT NULL
             CHECK (status IN ('en_preparacion', 'listo', 'en_camino', 'entregado', 'cancelado')),
  changed_at TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
             CHECK (changed_at = datetime(changed_at))
);

CREATE INDEX idx_order_status_history_order ON order_status_history (order_id, changed_at);

-- ===================================================================
-- Triggers: reglas que un CHECK no puede revisar (miran otras tablas)
-- ===================================================================

-- ---------- Roles ----------

CREATE TRIGGER trg_businesses_owner_role
BEFORE INSERT ON businesses
WHEN (SELECT role FROM users WHERE id = NEW.owner_user_id) IS NOT 'negocio'
BEGIN
  SELECT RAISE(ABORT, 'El responsable del negocio debe tener una cuenta de tipo negocio');
END;

CREATE TRIGGER trg_couriers_user_role
BEFORE INSERT ON couriers
WHEN (SELECT role FROM users WHERE id = NEW.user_id) IS NOT 'repartidor'
BEGIN
  SELECT RAISE(ABORT, 'El repartidor debe tener una cuenta de tipo repartidor');
END;

CREATE TRIGGER trg_businesses_owner_fixed
BEFORE UPDATE OF owner_user_id ON businesses
WHEN NEW.owner_user_id IS NOT OLD.owner_user_id
BEGIN
  SELECT RAISE(ABORT, 'No se puede cambiar el responsable de un negocio');
END;

CREATE TRIGGER trg_couriers_user_fixed
BEFORE UPDATE OF user_id ON couriers
WHEN NEW.user_id IS NOT OLD.user_id
BEGIN
  SELECT RAISE(ABORT, 'No se puede cambiar la cuenta de un repartidor');
END;

-- Un usuario con negocio o repartidor registrado no puede cambiar de rol.
CREATE TRIGGER trg_users_role_locked
BEFORE UPDATE OF role ON users
WHEN NEW.role IS NOT OLD.role
 AND (EXISTS (SELECT 1 FROM businesses WHERE owner_user_id = OLD.id)
      OR EXISTS (SELECT 1 FROM couriers WHERE user_id = OLD.id))
BEGIN
  SELECT RAISE(ABORT, 'No se puede cambiar el rol de una cuenta con solicitud registrada');
END;

-- ---------- Estados de las solicitudes ----------
-- Toda solicitud nace pendiente. Cambios permitidos:
--   pendiente → aprobado o rechazado; aprobado → suspendido; suspendido → aprobado.

CREATE TRIGGER trg_businesses_start_pending
BEFORE INSERT ON businesses
WHEN NEW.status IS NOT 'pendiente'
BEGIN
  SELECT RAISE(ABORT, 'Toda solicitud nueva empieza como pendiente');
END;

CREATE TRIGGER trg_couriers_start_pending
BEFORE INSERT ON couriers
WHEN NEW.status IS NOT 'pendiente'
BEGIN
  SELECT RAISE(ABORT, 'Toda solicitud nueva empieza como pendiente');
END;

CREATE TRIGGER trg_businesses_status_change
BEFORE UPDATE OF status ON businesses
WHEN NEW.status IS NOT OLD.status
 AND NOT ((OLD.status = 'pendiente' AND NEW.status IN ('aprobado', 'rechazado'))
       OR (OLD.status = 'aprobado' AND NEW.status = 'suspendido')
       OR (OLD.status = 'suspendido' AND NEW.status = 'aprobado'))
BEGIN
  SELECT RAISE(ABORT, 'Cambio de estado no permitido para esta solicitud');
END;

CREATE TRIGGER trg_couriers_status_change
BEFORE UPDATE OF status ON couriers
WHEN NEW.status IS NOT OLD.status
 AND NOT ((OLD.status = 'pendiente' AND NEW.status IN ('aprobado', 'rechazado'))
       OR (OLD.status = 'aprobado' AND NEW.status = 'suspendido')
       OR (OLD.status = 'suspendido' AND NEW.status = 'aprobado'))
BEGIN
  SELECT RAISE(ABORT, 'Cambio de estado no permitido para esta solicitud');
END;

-- ---------- Pedidos ----------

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

-- Montos, negocio, cliente y dirección no cambian después de crear el pedido.
CREATE TRIGGER trg_orders_fixed_data
BEFORE UPDATE OF customer_user_id, business_id, business_name, delivery_address,
                 delivery_reference, subtotal_cents, delivery_fee_cents, total_cents,
                 estimated_min_minutes, estimated_max_minutes, created_at,
                 delivery_latitude, delivery_longitude ON orders
BEGIN
  SELECT RAISE(ABORT, 'Los datos de un pedido confirmado no se modifican');
END;

-- en_preparacion → listo (el negocio; se asigna repartidor) o cancelado;
-- listo → en_camino (el repartidor lo recogió) o cancelado;
-- en_camino → entregado. Una vez recogido ya no se cancela.
-- Entregado y cancelado son finales.
CREATE TRIGGER trg_orders_status_change
BEFORE UPDATE OF status ON orders
WHEN NEW.status IS NOT OLD.status
 AND NOT ((OLD.status = 'en_preparacion' AND NEW.status IN ('listo', 'cancelado'))
       OR (OLD.status = 'listo' AND NEW.status IN ('en_camino', 'cancelado'))
       OR (OLD.status = 'en_camino' AND NEW.status = 'entregado'))
BEGIN
  SELECT RAISE(ABORT, 'Cambio de estado no permitido para este pedido');
END;

-- Asignación del repartidor: solo a un pedido listo (o al marcarlo listo),
-- una sola vez, y a un repartidor aprobado, disponible y con cupo.
-- El tope de 2 pedidos a la vez (listos o en camino) también está en
-- AppLimits.maxActiveOrdersPerCourier. Si cambia, hay que cambiarlo en los dos lugares.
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

-- Cada cambio de estado queda en el historial con su hora.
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

-- ---------- Detalle del pedido ----------

CREATE TRIGGER trg_order_items_insert_rules
BEFORE INSERT ON order_items
BEGIN
  SELECT RAISE(ABORT, 'El producto no existe')
  WHERE NOT EXISTS (SELECT 1 FROM products WHERE id = NEW.product_id);

  SELECT RAISE(ABORT, 'Un pedido solo puede tener productos de un mismo negocio')
  WHERE (SELECT business_id FROM products WHERE id = NEW.product_id)
        IS NOT (SELECT business_id FROM orders WHERE id = NEW.order_id);

  SELECT RAISE(ABORT, 'El pedido ya fue pagado y no se puede modificar')
  WHERE EXISTS (SELECT 1 FROM payments WHERE order_id = NEW.order_id);

  SELECT RAISE(ABORT, 'El nombre o el precio no coinciden con el producto')
  WHERE NOT EXISTS (SELECT 1 FROM products
                    WHERE id = NEW.product_id
                      AND name = NEW.product_name
                      AND price_cents = NEW.unit_price_cents);

  -- Regla del docente: máximo por producto.
  SELECT RAISE(ABORT, 'Se superó el máximo de unidades de este producto por pedido')
  WHERE NEW.quantity > (SELECT max_per_order FROM products WHERE id = NEW.product_id);

  -- Regla del docente: máximo 10 unidades en el pedido completo.
  SELECT RAISE(ABORT, 'Un pedido no puede tener más de 10 unidades')
  WHERE (SELECT COALESCE(SUM(quantity), 0) FROM order_items WHERE order_id = NEW.order_id)
        + NEW.quantity > 10;
END;

-- El detalle es un registro histórico: no se edita. Lo único permitido es que
-- product_id pase a NULL cuando el producto se borra (ON DELETE SET NULL).
CREATE TRIGGER trg_order_items_fixed
BEFORE UPDATE OF order_id, product_name, unit_price_cents, quantity ON order_items
BEGIN
  SELECT RAISE(ABORT, 'El detalle de un pedido no se modifica');
END;

CREATE TRIGGER trg_order_items_product_fixed
BEFORE UPDATE OF product_id ON order_items
WHEN NEW.product_id IS NOT NULL
BEGIN
  SELECT RAISE(ABORT, 'El detalle de un pedido no se modifica');
END;

-- ---------- Pagos ----------
-- El pago se registra al final de la transacción: aquí se revisa que el
-- pedido completo cuadre.

CREATE TRIGGER trg_payments_insert_rules
BEFORE INSERT ON payments
BEGIN
  SELECT RAISE(ABORT, 'El pedido no tiene productos')
  WHERE NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = NEW.order_id);

  SELECT RAISE(ABORT, 'El subtotal del pedido no coincide con sus productos')
  WHERE (SELECT subtotal_cents FROM orders WHERE id = NEW.order_id) IS NOT
        (SELECT SUM(unit_price_cents * quantity) FROM order_items WHERE order_id = NEW.order_id);

  SELECT RAISE(ABORT, 'El monto del pago no coincide con el total del pedido')
  WHERE NEW.amount_cents IS NOT (SELECT total_cents FROM orders WHERE id = NEW.order_id);
END;

CREATE TRIGGER trg_payments_fixed
BEFORE UPDATE ON payments
BEGIN
  SELECT RAISE(ABORT, 'Un pago registrado no se modifica');
END;

-- ---------- Reembolsos ----------

-- Al cancelar un pedido pagado con Yape/Plin o tarjeta se registra su
-- reembolso (simulado) por el monto pagado.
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

-- El pedido y el monto de un reembolso no cambian (la hora sí, para que los
-- datos de ejemplo tengan una hora coherente con su pedido).
CREATE TRIGGER trg_refunds_fixed
BEFORE UPDATE OF order_id, amount_cents ON refunds
BEGIN
  SELECT RAISE(ABORT, 'Un reembolso registrado no se modifica');
END;

-- La evidencia solo se guarda para un pedido entregado (la app marca
-- "entregado" y guarda la evidencia en la misma transacción).
CREATE TRIGGER trg_delivery_evidence_insert_rules
BEFORE INSERT ON delivery_evidence
BEGIN
  SELECT RAISE(ABORT, 'La evidencia solo se guarda para un pedido entregado')
  WHERE (SELECT status FROM orders WHERE id = NEW.order_id) IS NOT 'entregado';
END;

-- Una vez guardada, la evidencia no cambia.
CREATE TRIGGER trg_delivery_evidence_fixed
BEFORE UPDATE ON delivery_evidence
BEGIN
  SELECT RAISE(ABORT, 'La evidencia de entrega no se modifica');
END;

-- Versión del esquema. La 2 agregó el estado "listo" y el historial de
-- estados; la 3, las ubicaciones del mapa; la 4, la cola de pedidos, el
-- botón "Disponible" del repartidor y los reembolsos; la 5, la posición real
-- del repartidor y la evidencia de entrega (Fase 6). Las bases anteriores se
-- actualizan con assets/db/migrations/v<N>.sql.
PRAGMA user_version = 5;
