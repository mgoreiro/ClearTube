// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../lib/auth.dart';

Future<void> main(List<String> args) async {
  final auth = YtAuth(FileTokenStore(File(args[0])));
  await auth.load();
  if (!auth.isLoggedIn) {
    final c = await auth.startLogin();
    print('>>> Abre ${c.verificationUrl} e introduce el código: ${c.userCode}');
    await auth.completeLogin(c);
    print('>>> Login OK');
  } else {
    print('>>> Sesión guardada');
  }
  final yt = YoutubeExplode(httpClient: YoutubeHttpClient(AuthHttpClient(auth)));
  final clients = {
    'tv': YoutubeApiClient.tv,
    'androidVr': YoutubeApiClient.androidVr,
    'ios': YoutubeApiClient.ios,
    'android': YoutubeApiClient.android,
    'mweb': YoutubeApiClient.mweb,
  };
  for (final id in ['5SZYz7lZRRI', 'E9de-cmycx8', 'DLzxrzFCyOs', 'aqz-KE-bpKQ']) {
    for (final c in clients.entries) {
      try {
        final m = await yt.videos.streams.getManifest(id, ytClients: [c.value], requireWatchPage: false);
        final h = m.videoOnly.map((s) => s.videoResolution.height).fold(0, (a, b) => a > b ? a : b);
        print('$id ${c.key}: OK max=${h}p muxed=${m.muxed.length}');
      } catch (x) {
        print('$id ${c.key}: FAIL ${x.toString().replaceAll("\n", " ").substring(0, 140)}');
      }
    }
  }
  yt.close();
  exit(0);
}
