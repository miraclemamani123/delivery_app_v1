# app_delivey

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Cuentas de prueba

Datos ficticios para la demostración. Todas aparecen en "Cuentas de prueba"
de la pantalla de inicio de sesión: al tocar una se completan el correo y la
clave.

| Rol | Correo | Clave |
|---|---|---|
| Cliente | `demo@quillaexpress.test` | `demo123` |
| Super admin | `admin@quillaexpress.test` | `admin123` |
| Negocio (solicitud pendiente) | `negocio@quillaexpress.test` | `negocio123` |
| Repartidor (solicitud pendiente) | `repartidor@quillaexpress.test` | `repartidor123` |

Los responsables de los negocios y el repartidor de ejemplo también tienen
cuenta, con la clave `demo123`, y aparecen en "Cuentas de prueba" mientras
estén aprobados: `fogon@`, `selvadorada@`, `fruteria@`, `farmacia@`
(negocios) y `carlos@` (repartidor), todos `@quillaexpress.test`.

Los favoritos y los pedidos de ejemplo son del Usuario Demo.

Para probar los paneles: el del negocio con `fogon@quillaexpress.test` y el del
repartidor con `carlos@quillaexpress.test` (los dos con clave `demo123`).

## Mapa

- El cliente marca en el mapa dónde entregar (en el pago) y sigue su pedido
  desde **Mis Pedidos → "Seguir mi pedido"**.
- El repartidor ve en cada entrega el negocio y, al marcar **"Recogido"**, la
  casa del cliente y el recorrido.
- Las calles vienen de **OpenStreetMap** y **necesitan internet**. Sin
  conexión, el mapa muestra igual los puntos y el recorrido, sobre fondo liso.
- Las ubicaciones de ejemplo son aproximadas (centro de Quillabamba). La
  **posición del repartidor es simulada** (no hay GPS): avanza del negocio al
  cliente a 15 km/h desde que lo recoge, en línea recta.

## Repartidores y cola de pedidos

- Cada repartidor lleva como máximo **2 pedidos a la vez** y puede ponerse
  **"Disponible / No disponible"** desde su panel.
- El cliente paga normal. Cuando el negocio marca **"Pedido listo"**, se
  asigna un repartidor con cupo; si todos están ocupados, el pedido queda
  **"Buscando repartidor"** y se asigna solo al primero que se libere.
- Antes de pagar se revisa que haya lugar: sin repartidores disponibles (o
  con todos los lugares ocupados) no deja pagar; con pocos lugares avisa
  "Alta demanda".
- Si un pedido espera más de **15 minutos**, el negocio lo ve en rojo y el
  cliente puede **cancelarlo con reembolso** (simulado; en efectivo no se
  cobró nada).

Para probarlo con los datos de ejemplo: Carlos ya lleva un pedido en camino,
así que con el Usuario Demo haz dos pedidos al Fogón y márcalos "listo"
desde `fogon@`: el segundo queda en cola hasta que Carlos entregue uno.

## Base de datos

QuillaExpress usa una base de datos **SQLite incorporada**: es un archivo dentro
de la carpeta de documentos del usuario, sin servidor. SQLite viene incluido
en la app (paquete `sqlite3` 3.x), así que no hace falta instalarlo.

- **Esquema:** [`assets/db/schema.sql`](assets/db/schema.sql)
- **Diagrama entidad-relación:** [`docs/diagrama_er.md`](docs/diagrama_er.md)
- **Decisiones de diseño:** [`docs/decisiones_bd.md`](docs/decisiones_bd.md)

### Dónde queda el archivo

| Sistema | Ruta de `quillaexpress.db` |
|---|---|
| Linux | `~/Documentos/QuillaExpress/quillaexpress.db` (o `~/Documents/...` si el sistema está en inglés) |
| Windows | `C:\Users\<usuario>\Documents\QuillaExpress\quillaexpress.db` |

La carpeta es la de documentos que informa el sistema. En Windows, si
OneDrive sincroniza Documentos, puede estar dentro de la carpeta de OneDrive.

La primera vez que se abre la app se crean las tablas y se cargan los datos de
ejemplo de `lib/data/mock_data.dart`. Las veces siguientes se usan los datos
guardados.

El esquema va en la **versión 4**. Si el archivo es de una versión anterior, la
app lo actualiza sola al abrirlo, sin perder datos
([`assets/db/migrations/`](assets/db/migrations/)).

### Estados de un pedido

| Estado | Quién lo marca |
|---|---|
| En preparación | Se crea al pagar |
| Listo para recoger | El negocio ("Pedido listo"); se asigna un repartidor |
| En camino | El repartidor, al recogerlo en el negocio ("Marcar recogido") |
| Entregado | El repartidor ("Marcar entregado") |
| Cancelado | El negocio, solo antes de que lo recojan |

### Restablecer los datos de ejemplo

En **Acerca de**, mantén presionado el texto **"Versión 1.0.0"** y confirma
**Restablecer**. Se borran las cuentas, solicitudes y pedidos creados, se
cargan otra vez los datos de ejemplo, se cierra la sesión y se vacía el carrito.

También se puede cerrar la app y borrar el archivo `quillaexpress.db`.

### Tablas (10)

| Tabla | Para qué existe |
|---|---|
| `users` | Cuentas y su rol (cliente, negocio, repartidor, superadmin). La clave se guarda solo como hash PBKDF2 con sal. |
| `categories` | Categorías de los negocios. |
| `businesses` | Cada negocio y su solicitud (pendiente, aprobado, rechazado o suspendido). |
| `products` | Productos de cada negocio, con su máximo por pedido. |
| `favorites` | Negocios favoritos de cada usuario. |
| `couriers` | Cada repartidor y su solicitud. |
| `orders` | Pedidos, cada uno de un solo negocio. Su id es el número QX-1043... |
| `order_items` | Detalle del pedido, con nombre y precio copiados del momento de la compra. |
| `payments` | Pago de cada pedido: método, monto, "paga con" y vuelto. Nunca datos de tarjeta. |
| `order_status_history` | Cada cambio de estado del pedido con su hora (lo escriben triggers). |
