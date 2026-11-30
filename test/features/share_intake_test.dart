import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shareless/core/document/document_processor.dart';
import 'package:shareless/core/models/document.dart';
import 'package:shareless/core/platform/share_intake.dart';
import 'package:shareless/features/document_import/import_actions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('documentFromShare', () {
    final pngHeader = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]);

    test('a shared image opens as an image from "Shared from an app"', () {
      final doc = ImportActions.documentFromShare(
        SharedItem(name: 'IMG-20261130-WA0001.jpg', bytes: pngHeader),
        id: 'd1',
      );
      expect(doc.kind, DocumentKind.image);
      expect(doc.source, ImportSource.shared);
      expect(doc.name, 'IMG-20261130-WA0001.jpg');
    });

    test('a shared PDF without a name still opens', () {
      final pdf = Uint8List.fromList(utf8.encode('%PDF-1.7\n'));
      final doc = ImportActions.documentFromShare(SharedItem(bytes: pdf), id: 'd2');
      expect(doc.kind, DocumentKind.pdf);
      expect(doc.name, 'Shared file');
    });

    test('shared text uses the subject as its name', () {
      final doc = ImportActions.documentFromShare(
        const SharedItem(name: 'Trip details', text: 'Passport P1234567, call +91 98765 43210'),
        id: 'd3',
      );
      expect(doc.kind, DocumentKind.text);
      expect(doc.name, 'Trip details.txt');
      expect(doc.text, contains('P1234567'));
      expect(doc.source, ImportSource.shared);
    });

    test('shared text without a subject is called "Shared text"', () {
      final doc = ImportActions.documentFromShare(const SharedItem(text: 'hello'), id: 'd4');
      expect(doc.name, 'Shared text.txt');
    });

    test('a read error from the share is shown as an import error', () {
      expect(
        () => ImportActions.documentFromShare(const SharedItem(error: 'Shared files must be 20 MB or smaller.')),
        throwsA(isA<ImportException>().having((e) => e.message, 'message', contains('20 MB'))),
      );
    });

    test('an unsupported file type is refused', () {
      expect(
        () => ImportActions.documentFromShare(
          SharedItem(name: 'song.mp3', bytes: Uint8List.fromList([1, 2, 3, 4])),
        ),
        throwsA(isA<ImportException>()),
      );
    });
  });

  group('ShareIntake', () {
    const channel = MethodChannel('test/share_intent');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('take returns the pending share once', () async {
      var pending = <String, Object?>{'name': 'a.png', 'bytes': Uint8List.fromList([1, 2])};
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'takePending');
        final out = pending;
        pending = const {};
        return out.isEmpty ? null : out;
      });
      final intake = ShareIntake(channel: channel, supported: true);
      final first = await intake.take();
      expect(first?.name, 'a.png');
      expect(first?.bytes, [1, 2]);
      expect(await intake.take(), isNull);
    });

    test('a native error becomes a readable share error', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'boom'));
      final item = await ShareIntake(channel: channel, supported: true).take();
      expect(item?.error, contains('boom'));
    });

    test('does nothing where sharing in is not supported', () async {
      var called = false;
      messenger.setMockMethodCallHandler(channel, (_) async {
        called = true;
        return null;
      });
      expect(await ShareIntake(channel: channel, supported: false).take(), isNull);
      expect(called, isFalse);
    });

    test('a share arriving while open bumps arrivals', () async {
      final intake = ShareIntake(channel: channel, supported: true)..listen();
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('shareAvailable')),
        (_) {},
      );
      expect(intake.arrivals.value, 1);
    });
  });
}
