import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(MethodChannelContactPicker.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void reply(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  Matcher throwsPickerError(ContactPickerErrorCode code) => throwsA(
    isA<ContactPickerException>().having((e) => e.code, 'code', code),
  );

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('channel name matches the Kotlin handler', () {
    expect(
      MethodChannelContactPicker.channelName,
      'com.nordicledger.app/contact_picker',
    );
  });

  group('MethodChannelContactPicker.pickPhone', () {
    test(
      'returns name and raw number, invoking pickPhone with no args',
      () async {
        reply((_) async => {'name': 'Ravi Kumar', 'number': '+91 98450-12890'});
        final picked = await MethodChannelContactPicker().pickPhone();
        expect(
          picked,
          const PickedContact(name: 'Ravi Kumar', rawNumber: '+91 98450-12890'),
        );
        expect(calls.single.method, 'pickPhone');
        expect(calls.single.arguments, isNull);
      },
    );

    test('a null, blank or missing name becomes null', () async {
      for (final name in <Object?>[null, '', '   ']) {
        reply((_) async => {'name': name, 'number': '9845012890'});
        final picked = await MethodChannelContactPicker().pickPhone();
        expect(picked?.name, isNull, reason: 'name=$name');
        expect(picked?.rawNumber, '9845012890');
      }
      reply((_) async => {'number': '9845012890'});
      expect((await MethodChannelContactPicker().pickPhone())?.name, isNull);
    });

    test('trims the name', () async {
      reply((_) async => {'name': '  Asha ', 'number': '9845012890'});
      expect((await MethodChannelContactPicker().pickPhone())?.name, 'Asha');
    });

    test('null reply (cancelled) returns null', () async {
      reply((_) async => null);
      expect(await MethodChannelContactPicker().pickPhone(), isNull);
    });

    test('no_activity maps to noActivity', () {
      reply((_) async => throw PlatformException(code: 'no_activity'));
      expect(
        MethodChannelContactPicker().pickPhone(),
        throwsPickerError(ContactPickerErrorCode.noActivity),
      );
    });

    test('query_failed maps to queryFailed', () {
      reply(
        (_) async =>
            throw PlatformException(code: 'query_failed', message: 'boom'),
      );
      expect(
        MethodChannelContactPicker().pickPhone(),
        throwsA(
          isA<ContactPickerException>()
              .having((e) => e.code, 'code', ContactPickerErrorCode.queryFailed)
              .having((e) => e.message, 'message', 'boom'),
        ),
      );
    });

    test('an unknown error code maps to invalidReply', () {
      reply((_) async => throw PlatformException(code: 'weird'));
      expect(
        MethodChannelContactPicker().pickPhone(),
        throwsPickerError(ContactPickerErrorCode.invalidReply),
      );
    });

    test('no handler (not Android) maps to noActivity', () {
      expect(
        MethodChannelContactPicker().pickPhone(),
        throwsPickerError(ContactPickerErrorCode.noActivity),
      );
    });

    final malformed = <String, Object?>{
      'a string': 'not a map',
      'a list': ['9845012890'],
      'missing number': {'name': 'Ravi'},
      'null number': {'name': 'Ravi', 'number': null},
      'blank number': {'name': 'Ravi', 'number': '  '},
      'numeric number': {'name': 'Ravi', 'number': 9845012890},
      'non-string name': {'name': 42, 'number': '9845012890'},
    };
    for (final MapEntry(:key, :value) in malformed.entries) {
      test('malformed reply ($key) throws invalidReply', () {
        reply((_) async => value);
        expect(
          MethodChannelContactPicker().pickPhone(),
          throwsPickerError(ContactPickerErrorCode.invalidReply),
        );
      });
    }
  });

  group('PickedContact / ContactPickerException', () {
    test('value equality and toString', () {
      const a = PickedContact(name: 'A', rawNumber: '1');
      expect(a, const PickedContact(name: 'A', rawNumber: '1'));
      expect(
        a.hashCode,
        const PickedContact(name: 'A', rawNumber: '1').hashCode,
      );
      expect(a, isNot(const PickedContact(name: null, rawNumber: '1')));
      expect(a.toString(), 'PickedContact(A, 1)');
      expect(
        const ContactPickerException(
          ContactPickerErrorCode.queryFailed,
          'x',
        ).toString(),
        contains('queryFailed'),
      );
    });
  });

  group('contactPickerProvider', () {
    test('defaults to the method-channel implementation', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(contactPickerProvider),
        isA<MethodChannelContactPicker>(),
      );
    });

    test('can be overridden with a fake', () async {
      final fake = _FakePicker();
      final container = ProviderContainer(
        overrides: [contactPickerProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(contactPickerProvider).pickPhone(),
        const PickedContact(name: 'Fake', rawNumber: '9845012890'),
      );
    });
  });
}

class _FakePicker implements ContactPicker {
  @override
  Future<PickedContact?> pickPhone() async =>
      const PickedContact(name: 'Fake', rawNumber: '9845012890');
}
