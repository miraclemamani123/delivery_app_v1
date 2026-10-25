// lib/models/app_state.dart

import '../data/app_database.dart';
import '../data/partners_dao.dart';
import 'cart.dart';
import 'partner_repository.dart';
import 'session.dart';

/// Estado de toda la app: la base de datos y los ChangeNotifier que la leen.
/// Se carga antes de mostrar el Home, para que las pantallas lean al instante.
class AppState {
  final AppDatabase database;
  final Session session;
  final PartnerRepository partners;
  final Cart cart;

  AppState._(this.database, this.session, this.partners, this.cart);

  static Future<AppState> load(AppDatabase database) async {
    final partners = PartnerRepository(PartnersDao(database));
    await partners.load();
    return AppState._(database, Session(database), partners, Cart());
  }

  /// Borra lo creado y vuelve a los datos de ejemplo: cierra la sesión,
  /// vacía el carrito y vuelve a leer todo.
  Future<void> resetToSampleData() async {
    await database.resetToSampleData();
    session.logout();
    cart.clear();
    await partners.load();
  }

  void dispose() {
    session.dispose();
    partners.dispose();
    cart.dispose();
  }
}
