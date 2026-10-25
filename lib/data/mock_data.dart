// lib/data/mock_data.dart
//
// Datos de ejemplo de la app. Negocios, direcciones y pedidos son ficticios.
// Se cargan a la base de datos la primera vez que se abre la app (o al
// restablecer los datos de ejemplo desde Acerca de); ver SampleDataLoader.
//
// maxPerOrder: máximo de unidades por pedido de cada producto. Si no se
// indica, se usa AppLimits.defaultMaxPerProduct (ej. el café de p14).

import '../models/business.dart';
import '../models/geo_point.dart';
import '../models/order.dart';
import '../models/partner_application.dart';
import '../models/product.dart';
import '../models/user.dart';

class MockData {
  /// Cuentas de ejemplo para la demostración (sesión simulada).
  /// Correos con dominio .test y claves ficticias: se muestran en el login.
  static const List<User> users = [
    User(
      name: 'Usuario Demo',
      email: 'demo@quillaexpress.test',
      phone: '900000000',
      password: 'demo123',
    ),
    // El super admin es fijo: nunca se crea desde el registro.
    User(
      name: 'Admin QuillaExpress',
      email: 'admin@quillaexpress.test',
      phone: '900000009',
      password: 'admin123',
      role: UserRole.superadmin,
    ),
    // Tienen una solicitud pendiente (ver businessApplications y courierApplications).
    User(
      name: 'Rosa Demo',
      email: 'negocio@quillaexpress.test',
      phone: '900000010',
      password: 'negocio123',
      role: UserRole.negocio,
    ),
    User(
      name: 'Luis Demo',
      email: 'repartidor@quillaexpress.test',
      phone: '900000020',
      password: 'repartidor123',
      role: UserRole.repartidor,
    ),
  ];

  /// Cuentas de los responsables de los negocios y repartidores de ejemplo.
  /// Existen en la base, pero no se muestran en "Cuentas de prueba" del login.
  static const List<User> partnerUsers = [
    User(
      name: 'Jorge Demo',
      email: 'fogon@quillaexpress.test',
      phone: '900000101',
      password: 'demo123',
      role: UserRole.negocio,
    ),
    User(
      name: 'Elena Demo',
      email: 'selvadorada@quillaexpress.test',
      phone: '900000102',
      password: 'demo123',
      role: UserRole.negocio,
    ),
    User(
      name: 'Marco Demo',
      email: 'fruteria@quillaexpress.test',
      phone: '900000103',
      password: 'demo123',
      role: UserRole.negocio,
    ),
    User(
      name: 'Lucía Demo',
      email: 'farmacia@quillaexpress.test',
      phone: '900000104',
      password: 'demo123',
      role: UserRole.negocio,
    ),
    User(
      name: 'Carlos Demo',
      email: 'carlos@quillaexpress.test',
      phone: '900000201',
      password: 'demo123',
      role: UserRole.repartidor,
    ),
  ];

  // Valores iniciales de un negocio recién registrado.
  static const String newBusinessDeliveryTime = '30-45 min';
  static const double newBusinessDeliveryFee = 3.50;

  /// Solicitudes de negocios: los 4 negocios de ejemplo ya aprobados y una
  /// solicitud pendiente para la demo. RUC y correos ficticios.
  static final List<BusinessApplication> businessApplications = [
    BusinessApplication(
      id: 'b1',
      ownerEmail: 'fogon@quillaexpress.test',
      phone: '900000101',
      date: '02/09/2026',
      status: ApplicationStatus.aprobado,
      ruc: '20000000001',
      business: businesses[0],
    ),
    BusinessApplication(
      id: 'b2',
      ownerEmail: 'selvadorada@quillaexpress.test',
      phone: '900000102',
      date: '03/09/2026',
      status: ApplicationStatus.aprobado,
      business: businesses[1],
    ),
    BusinessApplication(
      id: 'b3',
      ownerEmail: 'fruteria@quillaexpress.test',
      phone: '900000103',
      date: '05/09/2026',
      status: ApplicationStatus.aprobado,
      business: businesses[2],
    ),
    BusinessApplication(
      id: 'b4',
      ownerEmail: 'farmacia@quillaexpress.test',
      phone: '900000104',
      date: '08/09/2026',
      status: ApplicationStatus.aprobado,
      ruc: '20000000004',
      business: businesses[3],
    ),
    const BusinessApplication(
      id: 'b5',
      ownerEmail: 'negocio@quillaexpress.test',
      phone: '900000010',
      date: '04/10/2026',
      status: ApplicationStatus.pendiente,
      ruc: '10000000005',
      business: Business(
        id: 'b5',
        name: 'Juguería La Cocona Feliz',
        category: 'Juguería',
        description: 'Jugos naturales y batidos con frutas del valle de La Convención.',
        address: 'Jr. Bolognesi 150, Quillabamba',
        deliveryTime: newBusinessDeliveryTime,
        rating: 0,
        deliveryFee: newBusinessDeliveryFee,
        products: [],
        location: (latitude: -12.8618, longitude: -72.6902),
      ),
    ),
  ];

  /// Solicitudes de repartidores: una aprobada y una pendiente para la demo.
  /// Placas ficticias.
  static const List<CourierApplication> courierApplications = [
    CourierApplication(
      id: 'r1',
      ownerEmail: 'carlos@quillaexpress.test',
      phone: '900000201',
      date: '15/09/2026',
      status: ApplicationStatus.aprobado,
      name: 'Carlos Demo',
      vehicle: VehicleType.bicicleta,
    ),
    CourierApplication(
      id: 'r2',
      ownerEmail: 'repartidor@quillaexpress.test',
      phone: '900000020',
      date: '04/10/2026',
      status: ApplicationStatus.pendiente,
      name: 'Luis Demo',
      vehicle: VehicleType.moto,
      plate: '0000-XX',
    ),
  ];

  /// Categorías que puede elegir un negocio al registrarse.
  static const List<String> businessCategories = [
    'Restaurante',
    'Panadería',
    'Frutas y Verduras',
    'Farmacia',
    'Juguería',
    'Bodega',
    'Otro',
  ];

  static const List<Business> businesses = [
    Business(
      id: 'b1',
      name: 'Restaurante El Fogón Quillabambino',
      category: 'Restaurante',
      description:
          'Comida típica de la selva cusqueña preparada a la leña: chicharrón, '
          'cecina, juanes y jugos de frutas del valle.',
      address: 'Jr. Espinar 245, Quillabamba',
      deliveryTime: '30-40 min',
      rating: 4.7,
      deliveryFee: 4.00,
      logoUrl: 'assets/images/fogon_logo.jpg',
      location: (latitude: -12.8629, longitude: -72.6919),
      products: [
        Product(
          id: 'p1',
          name: 'Chicharrón de Cerdo',
          description:
              'Chicharrón de cerdo frito en su propia grasa, con yuca sancochada, '
              'mote y sarsa criolla. Porción personal.',
          price: 18.00,
          imageUrl: 'assets/images/chicharron.jpg',
          maxPerOrder: 3,
        ),
        Product(
          id: 'p2',
          name: 'Sopa de Chayo',
          description:
              'Sopa tradicional de la casa, servida bien caliente con verduras '
              'y hierbas frescas del valle.',
          price: 12.00,
          imageUrl: 'assets/images/sopa_chayo.jpg',
          maxPerOrder: 3,
        ),
        Product(
          id: 'p3',
          name: 'Jugo de Cocona',
          description:
              'Jugo natural de cocona, fruta amazónica de sabor ácido y '
              'refrescante. Vaso de 500 ml.',
          price: 6.00,
          imageUrl: 'assets/images/jugo_cocona.jpg',
          maxPerOrder: 6,
        ),
        Product(
          id: 'p11',
          name: 'Juane de Gallina',
          description:
              'Arroz sazonado con gallina, aceituna y huevo, envuelto en hoja '
              'de bijao y cocido al vapor.',
          price: 15.00,
          maxPerOrder: 3,
        ),
        Product(
          id: 'p12',
          name: 'Cecina con Tacacho',
          description:
              'Cecina ahumada de cerdo con tacacho de plátano verde y '
              'chorizo regional.',
          price: 20.00,
          maxPerOrder: 3,
        ),
      ],
    ),
    Business(
      id: 'b2',
      name: 'Panadería Selva Dorada',
      category: 'Panadería',
      description:
          'Pan horneado cada mañana con productos de la zona: yuca, plátano, '
          'cacao y café de La Convención.',
      address: 'Av. Martín Pío Concha 410, Quillabamba',
      deliveryTime: '20-30 min',
      rating: 4.5,
      deliveryFee: 3.00,
      logoUrl: 'assets/images/selva_dorada_logo.jpg',
      location: (latitude: -12.8662, longitude: -72.6898),
      products: [
        Product(
          id: 'p4',
          name: 'Pan de Yuca',
          description:
              'Panecillo suave hecho con almidón de yuca y queso fresco. '
              'Precio por unidad.',
          price: 2.50,
          imageUrl: 'assets/images/pan_yuca.jpg',
          maxPerOrder: 8,
        ),
        Product(
          id: 'p5',
          name: 'Queque de Plátano',
          description:
              'Queque casero de plátano maduro con nueces y canela. '
              'Porción familiar para 6 personas.',
          price: 8.00,
          imageUrl: 'assets/images/queque_platano.jpg',
          maxPerOrder: 2,
        ),
        Product(
          id: 'p13',
          name: 'Empanada de Queso',
          description: 'Empanada horneada rellena de queso fresco de la zona.',
          price: 3.00,
          maxPerOrder: 6,
        ),
        Product(
          id: 'p14',
          name: 'Café de La Convención (250 g)',
          description:
              'Café molido de altura, cultivado y tostado en los valles de '
              'La Convención.',
          price: 15.00,
        ),
      ],
    ),
    Business(
      id: 'b3',
      name: 'Frutería La Quillabambina',
      category: 'Frutas y Verduras',
      description:
          'Frutas frescas traídas cada día desde las chacras del valle de '
          'La Convención.',
      address: 'Mercado Central de Quillabamba, puesto 18',
      deliveryTime: '25-35 min',
      rating: 4.8,
      deliveryFee: 3.50,
      logoUrl: 'assets/images/fruteria_logo.jpg',
      location: (latitude: -12.8607, longitude: -72.6945),
      products: [
        Product(
          id: 'p6',
          name: 'Piña Golden (unidad)',
          description: 'Piña dulce y jugosa, ideal para jugos y postres.',
          price: 4.00,
          imageUrl: 'assets/images/pina.jpg',
          maxPerOrder: 4,
        ),
        Product(
          id: 'p7',
          name: 'Cacao en Grano (500g)',
          description:
              'Cacao fermentado y secado al sol, listo para tostar o preparar '
              'chocolate casero.',
          price: 10.00,
          imageUrl: 'assets/images/cacao.jpg',
          maxPerOrder: 3,
        ),
        Product(
          id: 'p8',
          name: 'Palta Fuerte (kg)',
          description: 'Palta cremosa en su punto. Aproximadamente 3 unidades por kilo.',
          price: 5.50,
          imageUrl: 'assets/images/palta.jpg',
          maxPerOrder: 4,
        ),
        Product(
          id: 'p15',
          name: 'Plátano de Seda (mano)',
          description: 'Mano de plátano de seda maduro, de 12 a 14 unidades.',
          price: 4.50,
          maxPerOrder: 3,
        ),
      ],
    ),
    Business(
      id: 'b4',
      name: 'Farmacia San Martín',
      category: 'Farmacia',
      description:
          'Medicamentos de venta libre, cuidado personal y primeros auxilios.',
      address: 'Jr. Libertad 128, Quillabamba',
      deliveryTime: '15-25 min',
      rating: 4.6,
      deliveryFee: 3.00,
      logoUrl: 'assets/images/farmacia_logo.jpg',
      location: (latitude: -12.8648, longitude: -72.6941),
      products: [
        Product(
          id: 'p9',
          name: 'Paracetamol 500mg (caja)',
          description: 'Caja de 10 tabletas. Para dolor y fiebre. Venta libre.',
          price: 3.50,
          imageUrl: 'assets/images/paracetamol.jpg',
          maxPerOrder: 2,
        ),
        Product(
          id: 'p10',
          name: 'Alcohol en Gel 250ml',
          description: 'Gel antibacterial con 70% de alcohol, con aloe vera.',
          price: 7.00,
          imageUrl: 'assets/images/alcohol_gel.jpg',
          maxPerOrder: 4,
        ),
        Product(
          id: 'p16',
          name: 'Repelente de Insectos 120ml',
          description:
              'Protección contra zancudos durante varias horas. '
              'Indispensable en la selva.',
          price: 14.00,
          maxPerOrder: 3,
        ),
        Product(
          id: 'p17',
          name: 'Suero Oral (1 litro)',
          description: 'Rehidratante oral sabor naranja para los días de calor.',
          price: 4.50,
          maxPerOrder: 6,
        ),
      ],
    ),
  ];

  /// Dueño de los favoritos y pedidos de ejemplo: el Usuario Demo.
  static const String sampleCustomerEmail = 'demo@quillaexpress.test';
  static const List<String> favoriteBusinessIds = ['b1', 'b3'];

  /// Pedidos de ejemplo del Usuario Demo. Los que están en camino o entregados
  /// se asignan al repartidor aprobado de ejemplo (r1).
  static const String sampleCourierId = 'r1';
  static const List<Order> orders = [
    Order(
      id: 'QX-1042',
      businessName: 'Restaurante El Fogón Quillabambino',
      date: '03/10/2026',
      items: ['2 x Chicharrón de Cerdo', '1 x Jugo de Cocona'],
      total: 46.00,
      status: OrderStatus.enCamino,
      paymentMethod: PaymentMethod.yapePlin,
      estimatedTime: '30-40 min',
    ),
    Order(
      id: 'QX-1038',
      businessName: 'Panadería Selva Dorada',
      date: '28/09/2026',
      items: ['6 x Pan de Yuca', '1 x Queque de Plátano'],
      total: 26.00,
      status: OrderStatus.entregado,
      paymentMethod: PaymentMethod.efectivo,
      estimatedTime: '20-30 min',
      cashGiven: 30.00,
      changeDue: 4.00,
    ),
    Order(
      id: 'QX-1031',
      businessName: 'Farmacia San Martín',
      date: '20/09/2026',
      items: ['1 x Alcohol en Gel 250ml'],
      total: 10.00,
      status: OrderStatus.cancelado,
      paymentMethod: PaymentMethod.tarjeta,
      estimatedTime: '15-25 min',
    ),
  ];

  static const List<({String question, String answer})> faqs = [
    (
      question: '¿En qué zonas hacen delivery?',
      answer:
          'Repartimos en Quillabamba y sus sectores cercanos. El tiempo de '
          'entrega depende de cada negocio.',
    ),
    (
      question: '¿Cuánto cuesta el envío?',
      answer:
          'Cada negocio tiene su propio costo de envío, que ves en su detalle '
          'y en el carrito antes de confirmar.',
    ),
    (
      question: '¿Cómo puedo pagar?',
      answer:
          'Puedes pagar en efectivo al recibir tu pedido o con Yape/Plin al '
          'repartidor.',
    ),
    (
      question: '¿Puedo pedir de varios negocios a la vez?',
      answer:
          'No. Cada pedido es de un solo negocio. Si agregas un producto de '
          'otro negocio, te preguntamos si quieres vaciar el carrito primero.',
    ),
    (
      question: '¿Qué hago si mi pedido llega incompleto?',
      answer:
          'Escríbenos desde esta pantalla y te ayudamos con la reposición '
          'o devolución.',
    ),
  ];

  // Dirección de ejemplo precargada en el checkout (ficticia).
  static const String sampleAddress = 'Jr. Espinar 312, Quillabamba';
  static const String sampleReference = 'Frente a la plaza de armas, puerta verde';
  // Punto de entrega de ejemplo en el mapa (aproximado, ficticio).
  static const GeoPoint sampleDeliveryLocation = (latitude: -12.8641, longitude: -72.6908);

  // Números claramente ficticios: no pertenecen a nadie.
  static const String yapeNumber = '900 000 000';
  static const String yapeHolder = 'QuillaExpress (demostración)';
  static const String supportPhone = '900 000 000 (ficticio)';
  static const String supportEmail = 'soporte@quillaexpress.test';
}
