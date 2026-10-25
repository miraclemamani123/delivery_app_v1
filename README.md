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

Datos ficticios para la demostración. Las cuatro primeras aparecen en
"Cuentas de prueba" de la pantalla de inicio de sesión.

| Rol | Correo | Clave |
|---|---|---|
| Cliente | `demo@quillaexpress.test` | `demo123` |
| Super admin | `admin@quillaexpress.test` | `admin123` |
| Negocio (solicitud pendiente) | `negocio@quillaexpress.test` | `negocio123` |
| Repartidor (solicitud pendiente) | `repartidor@quillaexpress.test` | `repartidor123` |

Los responsables de los negocios y el repartidor de ejemplo también tienen
cuenta, con la clave `demo123`, pero no aparecen en el login:
`fogon@`, `selvadorada@`, `fruteria@`, `farmacia@` (negocios aprobados) y
`carlos@` (repartidor aprobado), todos `@quillaexpress.test`.

Los favoritos y los pedidos de ejemplo son del Usuario Demo.

Para probar los paneles: el del negocio con `fogon@quillaexpress.test` y el del
repartidor con `carlos@quillaexpress.test` (los dos con clave `demo123`).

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

El esquema va en la **versión 2**. Si el archivo es de la versión 1, la app lo
actualiza sola al abrirlo, sin perder datos
([`assets/db/migrations/v2.sql`](assets/db/migrations/v2.sql)).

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
