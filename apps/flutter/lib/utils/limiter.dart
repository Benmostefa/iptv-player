import 'dart:async';
import 'dart:collection';

/// Limite le nombre de tâches réseau en même temps, pour ne pas saturer
/// la connexion (les affiches doivent garder de la bande passante).
class Limiter {
  final int max;
  int _running = 0;
  final Queue<Completer<void>> _waiting = Queue();
  Limiter(this.max);

  Future<T> run<T>(Future<T> Function() task) async {
    if (_running >= max) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future;
    }
    _running++;
    try {
      return await task();
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeFirst().complete();
    }
  }
}
