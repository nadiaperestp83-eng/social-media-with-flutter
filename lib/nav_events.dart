import 'package:flutter/foundation.dart';

/// Pedido para trocar de aba (índice da página: 0 Home, 1 Perfil, 2 Conexões,
/// 3 Mapa, 4 Notificações). A barra de navegação atende e volta para null.
final ValueNotifier<int?> navRequest = ValueNotifier<int?>(null);
