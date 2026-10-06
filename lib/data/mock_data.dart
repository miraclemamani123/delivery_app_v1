// lib/data/mock_data.dart

import '../models/business.dart';
import '../models/product.dart';

class MockData {
  static final List<Business> businesses = [
    Business(
      id: 'b1',
      name: 'Restaurante El Fogón Quillabambino',
      category: 'Restaurante',
      logoUrl: 'assets/images/fogon_logo.jpg',
      products: [
        Product(
          id: 'p1',
          name: 'Chicharrón de Cerdo',
          price: 18.00,
          imageUrl: 'assets/images/chicharron.jpg',
        ),
        Product(
          id: 'p2',
          name: 'Sopa de Chayo',
          price: 12.00,
          imageUrl: 'assets/images/sopa_chayo.jpg',
        ),
        Product(
          id: 'p3',
          name: 'Jugo de Cocona',
          price: 6.00,
          imageUrl: 'assets/images/jugo_cocona.jpg',
        ),
      ],
    ),
    Business(
      id: 'b2',
      name: 'Panadería Selva Dorada',
      category: 'Panadería',
      logoUrl: 'assets/images/selva_dorada_logo.jpg',
      products: [
        Product(
          id: 'p4',
          name: 'Pan de Yuca',
          price: 2.50,
          imageUrl: 'assets/images/pan_yuca.jpg',
        ),
        Product(
          id: 'p5',
          name: 'Queque de Plátano',
          price: 8.00,
          imageUrl: 'assets/images/queque_platano.jpg',
        ),
      ],
    ),
    Business(
      id: 'b3',
      name: 'Frutería La Quillabambina',
      category: 'Frutas y Verduras',
      logoUrl: 'assets/images/fruteria_logo.jpg',
      products: [
        Product(
          id: 'p6',
          name: 'Piña Golden (unidad)',
          price: 4.00,
          imageUrl: 'assets/images/pina.jpg',
        ),
        Product(
          id: 'p7',
          name: 'Cacao en Grano (500g)',
          price: 10.00,
          imageUrl: 'assets/images/cacao.jpg',
        ),
        Product(
          id: 'p8',
          name: 'Palta Fuerte (kg)',
          price: 5.50,
          imageUrl: 'assets/images/palta.jpg',
        ),
      ],
    ),
    Business(
      id: 'b4',
      name: 'Farmacia San Martín',
      category: 'Farmacia',
      logoUrl: 'assets/images/farmacia_logo.jpg',
      products: [
        Product(
          id: 'p9',
          name: 'Paracetamol 500mg (caja)',
          price: 3.50,
          imageUrl: 'assets/images/paracetamol.jpg',
        ),
        Product(
          id: 'p10',
          name: 'Alcohol en Gel 250ml',
          price: 7.00,
          imageUrl: 'assets/images/alcohol_gel.jpg',
        ),
      ],
    ),
  ];
}