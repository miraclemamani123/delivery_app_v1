-- assets/db/migrations/v5.sql
--
-- Migración de la versión 4 a la 5 del esquema (Fase 6: capacidades nativas):
-- - orders.courier_latitude / courier_longitude / courier_location_at:
--   última posición real (GPS) del repartidor mientras lleva el pedido.
-- - tabla delivery_evidence: foto, ubicación y hora de la entrega.
-- Las columnas nuevas son opcionales, así que basta con ALTER TABLE ADD
-- COLUMN (no hay que reconstruir orders) y los pedidos existentes quedan sin
-- posición real ni evidencia. Las definiciones son copia de schema.sql.

ALTER TABLE orders ADD COLUMN courier_latitude REAL CHECK (courier_latitude BETWEEN -90 AND 90);
ALTER TABLE orders ADD COLUMN courier_longitude REAL CHECK (courier_longitude BETWEEN -180 AND 180
                                    AND ((courier_latitude IS NULL) = (courier_longitude IS NULL)));
ALTER TABLE orders ADD COLUMN courier_location_at TEXT CHECK (courier_location_at = datetime(courier_location_at)
                                    AND ((courier_latitude IS NULL) = (courier_location_at IS NULL)));

CREATE TABLE delivery_evidence (
  order_id     INTEGER PRIMARY KEY REFERENCES orders (id) ON DELETE CASCADE,
  photo_path   TEXT CHECK (photo_path IS NULL OR length(trim(photo_path)) > 0),
  latitude     REAL CHECK (latitude BETWEEN -90 AND 90),
  longitude    REAL CHECK (longitude BETWEEN -180 AND 180
                           AND ((latitude IS NULL) = (longitude IS NULL))),
  taken_at     TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
               CHECK (taken_at = datetime(taken_at))
);

CREATE TRIGGER trg_delivery_evidence_insert_rules
BEFORE INSERT ON delivery_evidence
BEGIN
  SELECT RAISE(ABORT, 'La evidencia solo se guarda para un pedido entregado')
  WHERE (SELECT status FROM orders WHERE id = NEW.order_id) IS NOT 'entregado';
END;

CREATE TRIGGER trg_delivery_evidence_fixed
BEFORE UPDATE ON delivery_evidence
BEGIN
  SELECT RAISE(ABORT, 'La evidencia de entrega no se modifica');
END;
