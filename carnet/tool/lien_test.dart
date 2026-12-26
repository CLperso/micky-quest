// Essai à la main (avec réseau) : une épingle publique donne-t-elle son image ?
import 'dart:io';

import 'package:carnet_micky/bac.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('épingles', () async {
    HttpOverrides.global = null;
    for (final u in ['https://www.pinterest.com/pin/135882113738294756/', 'https://www.pinterest.com/pin/44473115066719263/', 'https://fr.pinterest.com/pin/9007267999854481/']) {
      try {
        final b = await imageFromLink('Regarde $u');
        // ignore: avoid_print
        print('LIEN $u -> ${b == null ? 'rien' : '${b.length} octets ${b.take(3).toList()}'}');
      } catch (e) {
        // ignore: avoid_print
        print('LIEN $u -> $e');
      }
    }
    for (final b in ['https://www.pinterest.com/marthastewart/sewing-projects/', 'pinterest/official-news']) {
      try {
        final p = await findBoard(b), l = await fetchBoard(p!);
        final i = await imageFromLink(bigPin(l.first.$2));
        // ignore: avoid_print
        print('LIEN tableau $p -> ${l.length} épingles, image ${i?.length}');
      } catch (e) {
        // ignore: avoid_print
        print('LIEN tableau $b -> $e');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
