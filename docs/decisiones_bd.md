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
| `couriers` | El repartidor y su solicitud. |
| `orders` | El pedido. Siempre de un solo negocio. |
| `order_items` | El detalle del pedido, con nombre y precio copiados. |
| `payments` | El pago del pedido. Sin datos de tarjeta. |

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

Los pedidos funcionan igual: en preparación → en camino o cancelado;
en camino → entregado o cancelado. Entregado y cancelado son finales.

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
| Editar un pago | Un pago registrado no se modifica |
| Borrar un negocio con pedidos | `FOREIGN KEY constraint failed` |
