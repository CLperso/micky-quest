import 'dart:typed_data';

// Sur PC, le bac ne reste que le temps de la visite ; ce qui est posé sur une page, lui, est dans le carnet.
Future<Map<String, Uint8List>> readBac() async => {};
Future<void> writeBac(String name, Uint8List b) async {}
Future<void> removeBac(String name) async {}
Future<Map<String, Uint8List>> readInbox() async => {};
Future<void> removeInbox(String name) async {}
Future<String> readNote(String name) async => '';
Future<void> writeNote(String name, String t) async {}
