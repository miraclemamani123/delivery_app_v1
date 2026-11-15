# Diagrama entidad-relación de QuillaExpress

Base de datos SQLite incorporada en la app. El script completo está en
`assets/db/schema.sql`.

```mermaid
erDiagram
    users ||--o| businesses : "es responsable de"
    users ||--o| couriers : "trabaja como"
    users ||--o{ orders : "hace"
    users ||--o{ favorites : "marca"
    categories ||--o{ businesses : "clasifica"
    businesses ||--o{ products : "vende"
    businesses ||--o{ orders : "recibe"
    businesses ||--o{ favorites : "es marcado en"
    couriers |o--o{ orders : "reparte (opcional)"
    orders ||--|{ order_items : "contiene"
    products |o--o{ order_items : "se copia en"
    orders ||--|| payments : "se paga con"
    orders ||--|{ order_status_history : "registra"
    orders ||--o| refunds : "se reembolsa con"
    orders ||--o| delivery_evidence : "se prueba con"

    users {
        int id PK
        text name
        text email UK "en minúsculas"
        text phone
        text role "cliente | negocio | repartidor | superadmin"
        text password_hash "PBKDF2-SHA256"
        text password_salt
        int password_iterations
        text created_at
    }
    categories {
        int id PK
        text name UK
    }
    businesses {
        int id PK
        int owner_user_id FK "UK"
        int category_id FK
        text name
        text description
        text address
        text phone
        text ruc UK "opcional"
        text logo_url
        int delivery_min_minutes
        int delivery_max_minutes
        int delivery_fee_cents
        real rating
        text status "pendiente | aprobado | rechazado | suspendido"
        text rejection_reason "obligatorio si rechazado"
        text applied_at
        real latitude "mapa (opcional)"
        real longitude "mapa (opcional)"
    }
    products {
        int id PK
        int business_id FK
        text name
        text description
        int price_cents
        text image_url
        int max_per_order "1 a 10"
    }
    favorites {
        int user_id PK, FK
        int business_id PK, FK
        text created_at
    }
    couriers {
        int id PK
        int user_id FK "UK"
        text vehicle "moto | bicicleta | a_pie"
        text plate UK "solo moto"
        text status "pendiente | aprobado | rechazado | suspendido"
        text rejection_reason
        text applied_at
        int available "1 = recibe pedidos nuevos"
    }
    orders {
        int id PK "número correlativo: QX-1043"
        int customer_user_id FK
        int business_id FK "un solo negocio"
        int courier_id FK "al marcarlo listo, o en cola hasta que se libere uno"
        text business_name "copia"
        text status "en_preparacion | listo | en_camino | entregado | cancelado"
        text delivery_address
        text delivery_reference
        int subtotal_cents
        int delivery_fee_cents
        int total_cents
        int estimated_min_minutes
        int estimated_max_minutes
        text created_at
        real delivery_latitude "punto de entrega (opcional)"
        real delivery_longitude "punto de entrega (opcional)"
        real courier_latitude "última posición GPS del repartidor (opcional, v5)"
        real courier_longitude "última posición GPS del repartidor (opcional, v5)"
        text courier_location_at "hora de esa posición (v5)"
    }
    order_items {
        int id PK
        int order_id FK
        int product_id FK "NULL si el producto se borra"
        text product_name "copia"
        int unit_price_cents "copia"
        int quantity
    }
    payments {
        int id PK
        int order_id FK "UK: un pago por pedido"
        text method "efectivo | yape_plin | tarjeta"
        int amount_cents
        int cash_given_cents "paga con (solo efectivo)"
        int change_cents "vuelto (solo efectivo)"
        text paid_at
    }
    refunds {
        int id PK
        int order_id FK "UK: un reembolso por pedido"
        int amount_cents "el monto pagado"
        text refunded_at
    }
    delivery_evidence {
        int order_id PK "FK: una evidencia por pedido entregado"
        text photo_path "relativa a la carpeta de la app (opcional)"
        real latitude "dónde se entregó (opcional)"
        real longitude "dónde se entregó (opcional)"
        text taken_at "fecha y hora de la entrega"
    }
    order_status_history {
        int id PK
        int order_id FK
        text status "estado al que pasó"
        text changed_at "hora del cambio"
    }
```

## Cómo leer las relaciones

| Relación | Significado |
|---|---|
| users 1 — 0..1 businesses | Una cuenta de tipo negocio tiene como máximo un negocio. |
| users 1 — 0..1 couriers | Una cuenta de tipo repartidor tiene como máximo un registro de repartidor. |
| users 1 — 0..N orders | Un cliente puede hacer muchos pedidos. |
| categories 1 — 0..N businesses | Cada negocio pertenece a una categoría. |
| businesses 1 — 0..N products | Cada producto es de un solo negocio. |
| businesses 1 — 0..N orders | Cada pedido es de **un solo** negocio. |
| couriers 0..1 — 0..N orders | Un pedido no tiene repartidor hasta que el negocio lo marca "listo"; si todos están ocupados, espera en cola. Un repartidor lleva como máximo 2 a la vez. |
| orders 1 — 1..N order_items | Un pedido tiene al menos un producto. |
| products 0..1 — 0..N order_items | El detalle guarda una copia; si el producto se borra, queda la copia. |
| orders 1 — 1 payments | Cada pedido tiene un pago. |
| orders 1 — 1..N order_status_history | Cada cambio de estado del pedido queda registrado con su hora (lo escriben triggers). |
| orders 1 — 0..1 refunds | Un pedido cancelado que se pagó con Yape/Plin o tarjeta tiene su reembolso (lo escribe un trigger). |
| orders 1 — 0..1 delivery_evidence | Un pedido entregado puede tener su evidencia: foto, ubicación y hora (esquema v5). |
| users N — N businesses (favorites) | Un usuario marca varios negocios y un negocio es favorito de varios usuarios. |

## Estados del pedido (esquema versión 5, sin cambios desde la 4)

```mermaid
stateDiagram-v2
    [*] --> en_preparacion : el cliente paga
    en_preparacion --> listo : negocio "Pedido listo" (repartidor con cupo o cola)
    en_preparacion --> cancelado : negocio
    listo --> en_camino : repartidor "Recogido"
    listo --> cancelado : negocio, o el cliente tras 15 min en cola
    en_camino --> entregado : repartidor "Entregado"
    entregado --> [*]
    cancelado --> [*]
```
