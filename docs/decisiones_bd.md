# Decisiones de diseño de la base de datos

QuillaExpress usa una base de datos **SQLite incorporada**: es un archivo que
vive dentro de la carpeta de documentos de la app. No hay servidor.
El esquema está en `assets/db/schema.sql` y el diagrama en
`docs/diagrama_er.md`.

## Las tablas y para qué sirven

| Tabla | Para qué existe |
|---|---|
| `users` | Todas las cuentas. El rol decide qué ve cada uno. |
| `categories` | Para que "Restaurante" se escriba siempre igual. |
| `businesses` | El negocio **y** su solicitud en una sola fila. |
| `products` | El catálogo de cada negocio, con su máximo por pedido. |
| `favorites` | Los negocios favoritos de cada usuario. |
| `couriers` | El repartidor y su solicitud, con su botón "Disponible". |
| `orders` | El pedido. Siempre de un solo negocio. |
| `order_items` | El detalle del pedido, con nombre y precio copiados. |
| `payments` | El pago del pedido. Sin datos de tarjeta. |
| `refunds` | El reembolso (simulado) de un pedido cancelado que se pagó con Yape/Plin o tarjeta. |
| `order_status_history` | Cada cambio de estado del pedido, con su hora (para la línea de tiempo). |
| `delivery_evidence` | La prueba de entrega: foto, ubicación y hora (versión 5). |

## Decisiones, en palabras simples

### 1. El dinero se guarda en céntimos
S/ 18.50 se guarda como `1850`. Con decimales la computadora puede sumar
0.1 + 0.2 y obtener 0.30000000000000004. Con números enteros eso no pasa.

### 2. La solicitud y el negocio son la misma fila
Un negocio pendiente ya es un negocio; solo que no aparece en el Home hasta
que el super admin lo aprueba. Así no hay que unir dos tablas para todo. Lo
mismo con los repartidores.

### 3. Los estados se cuidan en dos capas
SQLite no tiene ENUM, así que:
- Un **CHECK** solo deja escribir valores válidos (`pendiente`, `aprobado`,
  `rechazado`, `suspendido`).
- Un **trigger** solo deja hacer cambios válidos:
  pendiente → aprobado o rechazado; aprobado → suspendido; suspendido → aprobado.
- Toda solicitud **nace pendiente**.
- El **motivo** es obligatorio si está rechazado, y no se permite si no lo está.

Los pedidos funcionan igual (esquema versión 2, con la cola de la 4):
- en preparación → **listo para recoger** (lo marca el negocio; en ese
  momento se asigna el repartidor, o espera en cola si todos están ocupados)
  o cancelado;
- listo → **en camino** (el repartidor lo marca "Recogido" en el negocio) o
  cancelado;
- en camino → **entregado** (lo marca el repartidor).

Una vez recogido ya no se cancela. Entregado y cancelado son finales. La
base exige repartidor para "en camino" y "entregado"; un pedido "listo" sin
repartidor está en la cola (ver la decisión 19).

### 4. El número del pedido es su id
`AUTOINCREMENT` nunca reutiliza un número, aunque se borre un pedido. Los
pedidos de ejemplo llegan al 1042; el siguiente es el **QX-1043**.

### 5. El pedido guarda una copia del nombre y del precio
Si mañana el chicharrón sube a S/ 20, el pedido de ayer sigue diciendo S/ 18.
Por eso el detalle del pedido y los pagos **no se pueden editar**: son
historial. Si se borra un producto, el pedido viejo conserva su nombre y precio.

### 6. Las reglas del docente también están en la base
- Cada producto tiene su `max_per_order` (de 1 a 10).
- Al agregar un producto al pedido, un trigger revisa su máximo propio y que
  el pedido completo no pase de **10 unidades**.

La app ya revisa estas reglas, pero si tuviera un error, la base igual lo frena.
El 10 también está en `AppLimits.maxPerOrder`: si cambia, se cambia en los dos.

### 7. Un pedido, un negocio
El negocio está en el pedido, no en cada producto. Un trigger rechaza un
producto de otro negocio y exige que el envío sea exactamente el de ese negocio.

### 8. El pago se registra al final y revisa que todo cuadre
Pedido, detalle y pago se guardan en **una sola transacción**: o se guarda
todo, o nada. El pago revisa que haya productos, que el subtotal sea la suma
del detalle y que el monto sea el total. En efectivo, el vuelto debe ser
"paga con" menos el total.

### 9. No hay columna para la tarjeta
No es que la app "decida no guardarla": la base **no tiene dónde**. Solo se
guarda el método, el monto, el "paga con" y el vuelto.

### 10. Claves con hash y sal
Nunca se guarda la clave. Se guarda:
- una **sal**: un valor aleatorio distinto para cada usuario, y
- el **hash** PBKDF2-SHA256 de la clave con esa sal (muchas vueltas de SHA-256), y
- las **iteraciones** usadas.

Se eligieron **100 000 iteraciones**: en la máquina de desarrollo el hash
tarda unos 0,37 s en modo debug, así un login tarda menos de 0,5 s. El cálculo
corre en otro *isolate* (otro hilo de Dart) para no congelar la pantalla. Como
las iteraciones se guardan por usuario, se pueden subir en el futuro sin romper
las claves ya guardadas.

Con la sal, dos personas con la misma clave tienen hashes distintos. Con las
muchas vueltas, adivinar claves por fuerza bruta es lento. Un CHECK rechaza
una clave guardada en texto plano.

### 11. Integridad referencial activa
`PRAGMA foreign_keys = ON` en cada conexión.
- **RESTRICT**: no se puede borrar un usuario o negocio que tenga pedidos.
- **CASCADE**: al borrar un negocio se borran sus productos; al borrar un
  pedido, su detalle y su pago.
- **SET NULL**: si se borra un producto, el detalle del pedido conserva la copia.
- Un índice parcial permite **un solo super admin**, y el registro de la app
  nunca lo crea.

### 12. Índices donde la app busca
- Negocios por estado (Home) y por categoría (Categorías).
- Pedidos por cliente y fecha (Mis Pedidos).
- Las columnas de llaves foráneas.

Algunos `UNIQUE` ya sirven de índice (por ejemplo, `products(business_id, name)`),
así que no se duplicaron.

### 13. Compatible con versiones antiguas de SQLite
No se usan tablas STRICT ni funciones nuevas. Además, la app trae su propio
SQLite: el paquete `sqlite3` (versión 3.x) lo compila e incluye dentro de la
app, así funciona igual en Ubuntu y en las PCs de la universidad con Windows,
aunque no tengan SQLite instalado. (El paquete `sqlite3_flutter_libs` que se
usaba antes para esto quedó obsoleto con `sqlite3` 3.x.)

### 14. Los roles son solo de interfaz
Los roles deciden qué pantallas se muestran. No es seguridad real: cualquiera
con el archivo de la base podría abrirlo. Para un sistema real se necesitaría
un servidor.

### 15. El historial de estados lo escribe la base
Cada vez que un pedido cambia de estado, un trigger guarda una fila en
`order_status_history` con el estado y la hora. La app nunca escribe esa
tabla: así no se puede "olvidar" un cambio, y el negocio, el repartidor y el
cliente ven la misma línea de tiempo (Preparando 12:00 · Listo 12:15 ·
En camino 12:25 · Entregado 12:45).

### 16. Migraciones: la base evoluciona sin perder datos
La versión del esquema se guarda en `PRAGMA user_version`. La versión 2
agregó el estado "listo" y el historial. Al abrir una base de la versión 1,
la app ejecuta `assets/db/migrations/v2.sql`:

1. Como SQLite no permite cambiar un CHECK, se **reconstruye** la tabla
   `orders`: se crea `orders_v2` con el CHECK nuevo, se copian todos los
   pedidos, se borra la vieja y se renombra la nueva.
2. Mientras tanto las **llaves foráneas están apagadas**: si no, borrar la
   tabla vieja borraría en cascada el detalle y los pagos.
3. Se activa `legacy_alter_table` para poder renombrar aunque otros triggers
   mencionen `orders`.
4. Todo va en **una transacción**: si algo falla, la base queda como estaba.
5. Al terminar, `PRAGMA foreign_key_check` comprueba que no quedó ningún dato
   huérfano.

Se probó con una base versión 1 con pedidos, detalle y pagos
(`test/migration_test.dart`) y con la base real de la máquina de desarrollo.

### 17. Ubicaciones para el mapa (versión 3)
- `businesses` tiene `latitude` y `longitude`; `orders`, el punto de entrega
  que el cliente marca en el mapa (`delivery_latitude` y `delivery_longitude`).
- Son **opcionales** (los negocios registrados por usuarios y los pedidos
  antiguos no tienen), pero **van juntas**: un CHECK no deja guardar solo una.
  Otro CHECK revisa que estén en rango (latitud de −90 a 90, longitud de −180
  a 180).
- El punto de entrega **no cambia** después de confirmar el pedido (el trigger
  `trg_orders_fixed_data` incluye las columnas nuevas).
- La migración a la versión 3 es simple: como las columnas son opcionales,
  basta `ALTER TABLE ... ADD COLUMN`, sin reconstruir tablas. También ubica
  los datos de ejemplo.

### 18. La posición del repartidor: estimada o real (GPS)
Hasta la versión 4 la posición era solo **simulada**: desde la hora de
"Recogido" (que ya está en `order_status_history`) avanza en línea recta del
negocio al punto de entrega a 15 km/h. Como se calcula en cualquier momento,
no hace falta guardarla. Desde la versión 5 se guarda también la posición
**real** (ver la decisión 21) y la simulada queda como respaldo.

### 19. Cola de repartidores, tope y botón "Disponible" (versión 4)
Como en las apps reales, el cliente **paga primero** y el repartidor se
asigna cuando la comida está lista. Si todos están ocupados, el pedido
**espera en cola** y se asigna solo al primero que se libere.

- **Tope:** un repartidor lleva como máximo **2 pedidos a la vez** (listos o
  en camino), para no cargar cantidades grandes. Lo revisa el trigger
  `trg_orders_courier_assign`, que además exige que el repartidor esté
  aprobado y **disponible** (`couriers.available`), que el pedido esté listo
  y que no cambie de repartidor una vez asignado. El número también está en
  `AppLimits.maxActiveOrdersPerCourier`.
- **Cola:** el pedido listo sin repartidor espera. La hora en que quedó listo
  ya está en `order_status_history`, así que el orden de llegada no necesita
  otra columna. Al **entregar** un pedido, al ponerse **disponible** o al
  **aprobar o reactivar** a un repartidor, la app asigna la cola en orden de
  llegada, dentro de la misma transacción.
- **Antes de pagar** se cuentan los lugares: repartidores disponibles × 2,
  menos los pedidos que todavía necesitan repartidor (en preparación o en
  cola). Sin repartidores disponibles, o sin lugares, no se deja pagar; con 2
  lugares o menos, se avisa "Alta demanda". Esta revisión está en la app y no
  en un trigger porque es una **previsión**: entre el pago y "listo" pasan
  minutos y los repartidores cambian.
- **Espera máxima:** pasados 15 minutos en cola, el negocio ve el pedido en
  rojo y el cliente puede cancelarlo. No se cancela solo: no hay servidor que
  lo haga si nadie tiene la app abierta, y la comida ya está hecha.
- **Migración:** para permitir "listo" sin repartidor hubo que cambiar un
  CHECK de `orders`, así que `v4.sql` reconstruye la tabla como `v2.sql`.
  `couriers.available` se agrega con `ALTER TABLE ... ADD COLUMN` (los
  repartidores existentes quedan disponibles).

### 20. Los reembolsos los registra la base
Al cancelar un pedido pagado con Yape/Plin o tarjeta, el trigger
`trg_orders_refund` guarda su reembolso en `refunds` por el monto pagado. En
efectivo no hay reembolso: se cobra al entregar, así que no se cobró nada.
La app nunca escribe la tabla, y `trg_refunds_insert_rules` no deja registrar
un reembolso de un pedido no cancelado, de un pago en efectivo ni por otro
monto. La migración crea el reembolso de los pedidos que ya estaban
cancelados, con la hora en que se cancelaron.

### 21. Posición real del repartidor y evidencia de entrega (versión 5)
Fase 6 (capacidades nativas): el celular del repartidor usa su GPS y su
cámara.

- **Última posición, no un historial:** `orders` guarda solo la **última**
  posición real del repartidor (`courier_latitude`, `courier_longitude`) y su
  hora (`courier_location_at`). Para que el cliente lo vea en el mapa basta
  la última; guardar cada punto llenaría la base sin usarse. Las tres van
  juntas (CHECK) y en rango.
- **Real o estimada:** si la posición es de hace 2 minutos o menos
  (`AppLimits.realPositionMaxAgeMinutes`), el cliente ve "Ubicación en tiempo
  real (GPS)". Si no hay posición o es más antigua (el repartidor cerró el
  panel, no dio permiso o no tiene GPS), ve "Posición estimada" (decisión
  18).
- **Sin servidor:** la posición pasa de un usuario a otro por la base
  incorporada, así que se ve en el **mismo celular** al cambiar de cuenta
  (repartidor → cliente). En una app real viajaría por un servidor.
- **Evidencia en su propia tabla:** `delivery_evidence` (una fila por pedido,
  con `order_id` como llave primaria) guarda la foto, dónde y cuándo se
  entregó. Es una tabla aparte porque solo existe para los pedidos
  entregados y queda más clara en el diagrama que cuatro columnas más en
  `orders`.
- **La foto no va en la base:** se copia en la carpeta de la app
  (`<documentos>/QuillaExpress/evidencias/`) y la base guarda su ruta
  **relativa** a esa carpeta (la ruta absoluta puede cambiar, por ejemplo en
  iOS al actualizar la app). Guardar la imagen como BLOB haría la base
  pesada.
- **Reglas en la base:** `trg_delivery_evidence_insert_rules` solo admite
  evidencia de un pedido entregado (la app marca "entregado" y guarda la
  evidencia en la misma transacción) y `trg_delivery_evidence_fixed` no deja
  modificarla. Foto y coordenadas son opcionales: sin cámara se puede
  entregar sin foto y sin permiso de ubicación, sin coordenadas.
- **Migración:** todo es nuevo u opcional, así que `v5.sql` usa
  `ALTER TABLE ... ADD COLUMN` y `CREATE TABLE`, sin reconstruir tablas. Los
  pedidos existentes quedan sin posición real ni evidencia. La prueba
  compara una base migrada con una nueva (mismas columnas, tablas, índices y
  triggers).

## Casos que la base rechaza (probados)

| Intento | Qué responde la base |
|---|---|
| Correo repetido | `UNIQUE constraint failed: users.email` |
| Segundo super admin | `UNIQUE constraint failed: users.role` |
| Clave en texto plano | `CHECK constraint failed: length(password_hash) = 64 ...` |
| Solicitud que nace aprobada | Toda solicitud nueva empieza como pendiente |
| Rechazo sin motivo | `CHECK constraint failed: (status = 'rechazado') = ...` |
| Pendiente → suspendido | Cambio de estado no permitido para esta solicitud |
| Moto sin placa | `CHECK constraint failed: (vehicle = 'moto') = ...` |
| Pedido a un negocio pendiente | Este negocio no está disponible para pedidos |
| Productos de dos negocios | Un pedido solo puede tener productos de un mismo negocio |
| 4 chicharrones (máximo 3) | Se superó el máximo de unidades de este producto por pedido |
| 11 unidades en el pedido | Un pedido no puede tener más de 10 unidades |
| Vuelto mal calculado | `CHECK constraint failed: CASE method ...` |
| Guardar un número de tarjeta | `table payments has no column named card_number` |
| "En camino" sin repartidor | `CHECK constraint failed: courier_id IS NOT NULL ...` |
| Un tercer pedido a la vez para un repartidor | El repartidor ya lleva el máximo de pedidos a la vez |
| Asignar a un repartidor no disponible | El repartidor no está disponible |
| Cambiar el repartidor de un pedido asignado | Un pedido asignado no cambia de repartidor |
| Reembolsar un pedido que no está cancelado | Solo se reembolsa un pedido cancelado |
| Editar el monto de un reembolso | Un reembolso registrado no se modifica |
| Posición del repartidor sin hora | `CHECK constraint failed: courier_location_at = ...` |
| Evidencia de un pedido que no está entregado | La evidencia solo se guarda para un pedido entregado |
| Cambiar la evidencia de una entrega | La evidencia de entrega no se modifica |
| Cancelar un pedido ya recogido | Cambio de estado no permitido para este pedido |
| Guardar solo la latitud de un negocio | `CHECK constraint failed: longitude BETWEEN -180 AND 180 ...` |
| Cambiar el punto de entrega de un pedido | Los datos de un pedido confirmado no se modifican |
| Editar un pago | Un pago registrado no se modifica |
| Borrar un negocio con pedidos | `FOREIGN KEY constraint failed` |
