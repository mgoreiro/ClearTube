// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

import 'auth.dart';

/// Guarda los tokens de forma protegida en el disco.
///
/// - Windows: DPAPI (`CryptProtectData`): el archivo solo lo puede descifrar el
///   mismo usuario de Windows en el mismo equipo. Sin dependencias nativas.
/// - Resto de plataformas: PENDIENTE (Keychain en macOS/iOS, libsecret en
///   Linux). Mientras tanto se guarda en un archivo de la carpeta de datos de
///   la app SIN cifrar y se avisa en el log.
class SecureTokenStore implements TokenStore {
  static final _log = Logger('Almacén');

  /// Solo para pruebas: cifra/descifra con DPAPI (Windows).
  static Uint8List dpapiProtect(Uint8List d) => _Dpapi.protect(d);
  static Uint8List dpapiUnprotect(Uint8List d) => _Dpapi.unprotect(d);

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}session.bin');
  }

  @override
  Future<String?> read() async {
    final f = await _file();
    if (!await f.exists()) return null;
    final bytes = await f.readAsBytes();
    if (!Platform.isWindows) return utf8.decode(bytes);
    return utf8.decode(_Dpapi.unprotect(bytes));
  }

  @override
  Future<void> write(String json) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final raw = Uint8List.fromList(utf8.encode(json));
    if (Platform.isWindows) {
      await f.writeAsBytes(_Dpapi.protect(raw), flush: true);
    } else {
      _log.warning('Esta plataforma aún no tiene almacén seguro: token sin cifrar');
      await f.writeAsBytes(raw, flush: true);
    }
  }

  @override
  Future<void> delete() async {
    final f = await _file();
    if (await f.exists()) await f.delete();
  }
}

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;
  external Pointer<Uint8> pbData;
}

typedef _CryptC = Int32 Function(Pointer<_DataBlob>, Pointer<Void>, Pointer<_DataBlob>,
    Pointer<Void>, Pointer<Void>, Uint32, Pointer<_DataBlob>);
typedef _CryptDart = int Function(Pointer<_DataBlob>, Pointer<Void>, Pointer<_DataBlob>,
    Pointer<Void>, Pointer<Void>, int, Pointer<_DataBlob>);
typedef _FreeC = Pointer<Void> Function(Pointer<Void>);
typedef _FreeDart = Pointer<Void> Function(Pointer<Void>);

class _Dpapi {
  static final _crypt = DynamicLibrary.open('crypt32.dll');
  static final _kernel = DynamicLibrary.open('kernel32.dll');
  static final _protect = _crypt.lookupFunction<_CryptC, _CryptDart>('CryptProtectData');
  static final _unprotect = _crypt.lookupFunction<_CryptC, _CryptDart>('CryptUnprotectData');
  static final _localFree = _kernel.lookupFunction<_FreeC, _FreeDart>('LocalFree');

  static Uint8List protect(Uint8List data) => _run(_protect, data);
  static Uint8List unprotect(Uint8List data) => _run(_unprotect, data);

  static Uint8List _run(_CryptDart fn, Uint8List data) {
    final input = calloc<_DataBlob>();
    final output = calloc<_DataBlob>();
    final buf = calloc<Uint8>(data.length);
    try {
      buf.asTypedList(data.length).setAll(0, data);
      input.ref
        ..cbData = data.length
        ..pbData = buf;
      final ok = fn(input, nullptr, nullptr, nullptr, nullptr, 0, output);
      if (ok == 0) throw StateError('DPAPI falló (no se pudo cifrar/descifrar)');
      final result = Uint8List.fromList(output.ref.pbData.asTypedList(output.ref.cbData));
      _localFree(output.ref.pbData.cast());
      return result;
    } finally {
      calloc.free(buf);
      calloc.free(input);
      calloc.free(output);
    }
  }
}
