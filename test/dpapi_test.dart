// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cleartube/secure_token_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DPAPI: ida y vuelta, y el cifrado no deja el texto a la vista', () {
    final plain = Uint8List.fromList(utf8.encode('{"refresh_token":"secreto-de-prueba"}'));
    final enc = SecureTokenStore.dpapiProtect(plain);
    expect(utf8.decode(enc, allowMalformed: true).contains('secreto-de-prueba'), isFalse);
    expect(SecureTokenStore.dpapiUnprotect(enc), plain);
  }, skip: !Platform.isWindows);
}
