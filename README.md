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
- Las ubicaciones de ejemplo son aproximadas (centro de Quillabamba). Si el
  repartidor comparte su GPS, el cliente lo ve en **tiempo real**; si no, ve
  una **posición estimada**: avanza del negocio al cliente a 15 km/h desde que
  lo recoge, en línea recta (ver "Capacidades nativas").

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

## Capacidades nativas

QuillaExpress usa hardware real del celular. Todo es **opcional**: en Windows,
Linux, en las pruebas o en un celular sin GPS, cámara o huella, la función se
oculta o se usa el comportamiento anterior, y la app nunca se cierra.

| Función | Cómo se hace | Paquete |
|---|---|---|
| Batería del repartidor | Canal nativo propio `quillaexpress/bateria` (Kotlin, `BatteryManager`) | ninguno |
| Permiso de ubicación | Se pide en tiempo de ejecución, con explicación previa | `geolocator` |
| "Usar mi ubicación actual" | GPS en el pago | `geolocator` |
| Seguimiento en tiempo real | GPS del repartidor guardado en el pedido | `geolocator` |
| Foto de evidencia de entrega | Cámara, con ubicación y hora | `image_picker` |
| Confirmar el pago | Huella, rostro o PIN del celular | `local_auth` |

La ubicación solo se usa con la app abierta (no hay ubicación en segundo
plano).

### Cómo probar cada función en Android

Instala la app en un celular Android con `flutter run` (o el APK de
`flutter build apk`). En el emulador, la ubicación se cambia en
**Extended controls → Location** y la huella en **Extended controls →
Fingerprint** (antes registra una huella en Ajustes → Seguridad).

1. **Batería.** Entra como repartidor (`carlos@quillaexpress.test` /
   `demo123`). Debajo de "Disponible" aparece **"Batería: N %"**. Con menos
   del 20 % (en el emulador: Extended controls → Battery), al ponerte
   "Disponible" aparece un aviso, pero igual quedas disponible.
2. **Permiso de ubicación.** Como repartidor, apaga y prende **"Disponible"**.
   - Con el GPS del celular apagado: ofrece **"Abrir ajustes"** de ubicación.
   - Primera vez: la app explica para qué la usa y después el sistema pide el
     permiso.
   - Si elegiste "No permitir" dos veces (bloqueado): ofrece abrir los
     ajustes de la app.
   - Si diste solo la **ubicación aproximada**: avisa que se necesita la
     precisa.
   - Sin permiso, el repartidor igual trabaja y el cliente ve la posición
     estimada.
3. **"Usar mi ubicación actual".** Como cliente (`demo@quillaexpress.test` /
   `demo123`), agrega productos y ve al pago. Debajo de "Toca el mapa…" toca
   **"Usar mi ubicación actual"**: el marcador va a tu posición. Tocar el mapa
   sigue funcionando.
4. **Seguimiento en tiempo real (en el mismo celular).**
   1. Como cliente, haz un pedido al Fogón. Cierra sesión.
   2. Como negocio (`fogon@quillaexpress.test` / `demo123`), márcalo **"Pedido
      listo"**. Cierra sesión.
   3. Como repartidor (`carlos@`), con permiso de ubicación, toca **"Marcar
      recogido"**. En la tarjeta aparece **"Compartiendo tu ubicación
      (GPS)"**. Muévete (o cambia la ubicación del emulador) más de 10 m.
   4. Cierra sesión y entra como cliente: **Mis Pedidos → "Seguir mi
      pedido"** dice **"Ubicación en tiempo real (GPS)"**. Si pasaron más de 2
      minutos desde la última posición, dice **"Posición estimada"**.
5. **Foto de evidencia.** Como repartidor, en "En camino" toca **"Marcar
   entregado"** y confirma: se abre la cámara. Toma la foto y el pedido queda
   entregado con foto, hora y (si hay permiso) ubicación. Si cierras la
   cámara sin foto, **no** se marca entregado. Después, como cliente, en **Mis
   Pedidos** toca **"Ver evidencia de entrega"**.
   - En Windows o Linux no hay cámara: puedes elegir una imagen desde un
     archivo o entregar sin foto.
6. **Huella al pagar.** Con una huella registrada en el celular, como
   cliente toca **"Confirmar y pagar"**: el sistema pide la huella (o el PIN,
   como respaldo) para **"Confirma el pago de S/ X"**. Si cancelas o fallas,
   no se paga y la app dice por qué (sin huellas registradas, demasiados
   intentos, etc.). Sin huella registrada, el pago sigue como siempre.

### Detalles técnicos

- `MainActivity` hereda de `FlutterFragmentActivity` (lo pide `local_auth`)
  y ahí también vive el canal de batería.
- Permisos de Android: `INTERNET`, `ACCESS_FINE_LOCATION`,
  `ACCESS_COARSE_LOCATION` y `USE_BIOMETRIC`. No se declara `CAMERA`:
  `image_picker` abre la cámara del sistema.
- iOS (`Info.plist`): `NSLocationWhenInUseUsageDescription`,
  `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` y
  `NSFaceIDUsageDescription`. No se probó en iOS (se necesita una Mac).
- Las fotos se guardan en `<documentos>/QuillaExpress/evidencias/`; la base
  guarda la ruta relativa. "Restablecer datos de ejemplo" las borra.
- Las pruebas usan GPS, cámara y huella falsos (`test/helpers/`), así que no
  necesitan hardware.

## Asistente con IA

Tema expuesto por un compañero ("Chatbot con Gemini en Flutter") e
incorporado al proyecto. Usa Gemini, la IA de Google, por HTTP (paquete
`http`), sin Firebase, con la respuesta en streaming.

- **Cliente (o sin sesión):** el robot del Inicio (y "¿No encuentras tu
  respuesta?" en Ayuda) abre el **Asistente QuillaExpress**. Conoce los
  negocios aprobados, sus productos y precios, lo más pedido y los pedidos
  en curso del usuario, todo leído de la base. Debajo de su respuesta
  aparecen botones con lo que recomendó que abren el detalle del producto o
  del negocio; un código que no existe en la base no crea botón. La IA nunca
  agrega al carrito: el cliente agrega desde el detalle, con los límites de
  siempre.
- **Negocio:** en "Agregar / Editar producto", **"Sugerir descripción con
  IA"** escribe la descripción a partir del nombre y el precio. El dueño la
  revisa antes de guardar ("Deshacer" la devuelve).
- A Google solo se envía el catálogo y, de los pedidos en curso, número,
  negocio, productos, estado y total. Nunca teléfono, dirección, correo,
  claves ni datos de pago.

### Cómo activarlo

La clave **no está en el código** (no se sube al repositorio). Genera una
gratis en [Google AI Studio](https://aistudio.google.com/apikey) y pásala al
ejecutar:

```bash
flutter run --dart-define=GEMINI_API_KEY=tu_clave
# Si Google retira el modelo, se cambia sin tocar el código:
flutter run --dart-define=GEMINI_API_KEY=tu_clave --dart-define=GEMINI_MODEL=otro-modelo
```

Sin clave, el robot y el botón de la descripción no aparecen y la app
funciona como antes. Sin internet, con la clave inválida o con el límite
gratuito superado, el chat muestra un mensaje claro y nunca se cierra. La
clave queda dentro de la app compilada: sirve para la clase, pero no se debe
publicar un APK con ella.

Pruébalo con: *"¿Qué me recomiendas?"*, *"Algo rico por menos de S/ 15"*,
*"¿Cómo va mi pedido?"* (como `demo@quillaexpress.test`) y *"¿Quién ganó el
último mundial?"* (debe decir que solo ayuda con la app). Las pruebas usan
un Gemini falso y nunca salen a internet.

## Pruebas y calidad

Tema expuesto por un compañero ("Testing y aseguramiento de calidad").
QuillaExpress tiene **323 pruebas automáticas en 31 archivos** (`test/`) que
corren en segundos, sin celular y sin internet:

```bash
flutter test                                   # todas
flutter test --reporter expanded test/trampas_test.dart   # una, con el nombre de cada prueba
```

Ideas del taller aplicadas al proyecto:

- **La base se pasa por parámetro (inyección de dependencias).** Las clases
  reciben la base de datos; la app les da el archivo real y las pruebas una
  **SQLite en memoria** nueva para cada prueba
  (`test/helpers/test_database.dart`). Lo mismo con el hardware y la red:
  GPS, cámara, huella y Gemini son **falsos** en las pruebas
  (`test/helpers/`), así nunca tocan datos reales ni internet.
- **Patrón Preparar · Actuar · Verificar** y **valores límite**: 10 unidades
  se aceptan y 11 no; un producto con máximo 6 acepta 6 y rechaza 7.
- **"El servidor no confía en la app"** (`test/trampas_test.dart`). La app
  valida para ayudar al usuario; la base (CHECK y triggers) valida para
  proteger los datos. Estas pruebas son el "tramposo": escriben SQL directo,
  sin pasar por la app (bajar el precio, envío gratis, pagar menos, saltar
  de "en preparación" a "entregado", evidencia falsa, clave en texto plano…),
  y comprueban que la base rechaza cada trampa con su mensaje.
- **Tus datos son solo tuyos** (`test/privacidad_test.dart`). Dos clientes en
  la misma base: cada uno ve solo sus pedidos y favoritos, sin sesión no se
  paga, un negocio no ve ni cambia pedidos de otro y un repartidor no ve los
  de otro.

### Demostración: romperlo a propósito

Una prueba que nunca falla no demuestra nada. Para verlo en clase:

1. En `assets/db/schema.sql`, en el trigger `trg_order_items_insert_rules`,
   cambia `+ NEW.quantity > 10;` por `+ NEW.quantity > 11;` (el error más
   común en los bordes) y guarda.
2. Ejecuta `flutter test --reporter expanded test/trampas_test.dart`: la
   prueba **"pedido completo: 10 unidades sí, 11 no"** se pone en rojo con
   *"La base aceptó la trampa: debió rechazarla"*; las demás siguen en verde.
3. Vuelve a poner `> 10`, guarda y ejecuta otra vez: todo en verde.

Otra: en `lib/data/orders_dao.dart`, en `ordersOf`, cambia el filtro
`'o.customer_user_id = (SELECT id FROM users WHERE email = ?)'` por
`'? IS NOT NULL'` (todos verían los pedidos de todos). La prueba **"cada
cliente ve solo sus pedidos"** de `test/privacidad_test.dart` lo atrapa.

## CI/CD con GitHub Actions

Tema expuesto por un compañero ("DevOps móvil y despliegue"). Dos
pipelines en `.github/workflows/`:

| Pipeline | Cuándo corre | Qué hace |
|---|---|---|
| `ci.yml` | Cada push a `main`/`master` y cada Pull Request | `flutter analyze` → `flutter test` (todas las pruebas) → si pasan, compila un APK de prueba y lo deja en **Artifacts** |
| `release.yml` | Al subir un tag `v*` (ej. `v1.0.0`) | Vuelve a probar todo → crea la llave desde los Secrets → compila el **APK y el AAB firmados** → los publica en **Releases** |

Los dos usan Flutter 3.47.2 (la del proyecto). Si una prueba falla, no se
compila nada (`needs: test`). Las pruebas no usan internet ni hardware, así
que corren igual en la máquina de GitHub.

### Firma

- `android/app/build.gradle.kts` firma el release con la llave de
  `android/key.properties` **si existe**; si no, con la de debug como
  siempre (`flutter run --release` sigue funcionando sin llave).
- `key.properties` y `*.jks` están en `android/.gitignore`: **la llave nunca
  se sube**. En GitHub se arma desde 4 Secrets.
- La clave de Gemini no va en el release: el APK publicado sale sin el
  asistente (una clave dentro de un APK público se puede extraer).

### Ponerlo en marcha (una sola vez)

1. **Subir el proyecto a GitHub.** Crea el repositorio vacío en
   github.com/new (sin README) y, en la carpeta del proyecto:
   `git remote add origin https://github.com/TU_USUARIO/quillaexpress.git`
   y `git push -u origin master`. En **Actions** aparece **CI** en amarillo
   y luego en verde (unos 5 min); abajo, en Artifacts, el APK de prueba.
2. **Crear la llave, fuera del proyecto:**
   `mkdir -p ~/keys && keytool -genkeypair -v -keystore ~/keys/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
   (anota la contraseña y guarda una copia del archivo: sin ella no se
   pueden publicar actualizaciones).
3. **Secrets** (Settings → Secrets and variables → Actions → New repository
   secret): `KEYSTORE_BASE64` (lo que da `base64 -w 0 ~/keys/upload-keystore.jks`),
   `KEYSTORE_PASSWORD` y `KEY_PASSWORD` (la contraseña del paso 2) y
   `KEY_ALIAS` (`upload`).
4. **Publicar una versión:** `git tag v1.0.0 && git push origin v1.0.0`. En
   unos minutos, **Releases → v1.0.0** tiene `quillaexpress-v1.0.0.apk`
   (para instalar en el celular) y `.aab` (para Play Store).

### Demostración: el CI detiene un error

1. `git switch -c prueba-rojo`
2. Rompe una regla, por ejemplo la de "Romperlo a propósito" (`> 10` →
   `> 11` en `assets/db/schema.sql`).
3. `git commit -am "Error a propósito" && git push -u origin prueba-rojo`
   y abre el Pull Request: **Analizar y testear** sale en rojo ✗ y el APK
   ni siquiera se compila.
4. `git revert --no-edit HEAD && git push`: vuelve a verde. Cierra el PR
   sin fusionar y vuelve con `git switch master`.

Para Play Store faltaría cambiar el `applicationId` (`com.example.app_delivey`
no se acepta allí), la cuenta de desarrollador y subir el `.aab`.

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

El esquema va en la **versión 5**. Si el archivo es de una versión anterior, la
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

### Tablas (12)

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
| `refunds` | Reembolso simulado de un pedido cancelado pagado con Yape/Plin o tarjeta (lo escribe un trigger). |
| `order_status_history` | Cada cambio de estado del pedido con su hora (lo escriben triggers). |
| `delivery_evidence` | Evidencia de entrega: foto, ubicación y hora (Fase 6). |
