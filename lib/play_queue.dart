// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

/// Cola de reproducción: la lista de la que se eligió un vídeo, para poder
/// seguir con el siguiente al terminar (o volver al anterior).
class PlayQueue<T> {
  var _items = <T>[];
  var _index = -1;

  /// Sustituye la cola por [items], con [index] como el vídeo en reproducción.
  void set(List<T> items, int index) {
    _items = List.of(items);
    _index = index >= 0 && index < _items.length ? index : -1;
  }

  void clear() {
    _items = [];
    _index = -1;
  }

  T? get current => _index >= 0 ? _items[_index] : null;
  T? get peekNext => hasNext ? _items[_index + 1] : null;
  T? get peekPrevious => hasPrevious ? _items[_index - 1] : null;

  bool get hasNext => _index >= 0 && _index + 1 < _items.length;
  bool get hasPrevious => _index > 0;
  int get length => _items.length;
  int get index => _index;

  /// Avanza y devuelve el nuevo vídeo actual, o null si no hay siguiente.
  T? moveNext() {
    if (!hasNext) return null;
    _index++;
    return _items[_index];
  }

  /// Retrocede y devuelve el nuevo vídeo actual, o null si no hay anterior.
  T? movePrevious() {
    if (!hasPrevious) return null;
    _index--;
    return _items[_index];
  }
}
