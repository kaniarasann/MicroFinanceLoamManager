import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'contact_picker.g.dart';

/// A phone number the user picked from the system contacts app.
///
/// [rawNumber] is exactly what the contact stores (spaces, dashes, `+91`,
/// `0` prefix …); normalise it with `IndianPhone.toE164`.
class PickedContact {
  const PickedContact({required this.name, required this.rawNumber});

  /// The contact's display name, or null when it has none.
  final String? name;
  final String rawNumber;

  @override
  bool operator ==(Object other) =>
      other is PickedContact &&
      other.name == name &&
      other.rawNumber == rawNumber;

  @override
  int get hashCode => Object.hash(name, rawNumber);

  @override
  String toString() => 'PickedContact($name, $rawNumber)';
}

/// Snackbar shown when a pick fails for any reason (never crash; the user
/// can type the number instead).
const String contactUnreadableMessage =
    "Couldn't read that contact. Try again or type the number.";

/// Why a contact pick failed.
enum ContactPickerErrorCode {
  /// No activity to launch the picker from, or another pick is in flight.
  noActivity,

  /// The picked row couldn't be read.
  queryFailed,

  /// The platform replied with something this side doesn't understand.
  invalidReply,
}

/// A failed contact pick. A cancelled pick is not an error (null).
class ContactPickerException implements Exception {
  const ContactPickerException(this.code, [this.message]);

  final ContactPickerErrorCode code;

  /// Diagnostic detail only; never shown to the user.
  final String? message;

  @override
  String toString() => 'ContactPickerException($code, $message)';
}

/// Picks one phone number through the system contact picker. No
/// READ_CONTACTS permission is involved.
abstract interface class ContactPicker {
  /// The picked contact, or null when the user cancelled.
  ///
  /// Throws [ContactPickerException] on failure.
  Future<PickedContact?> pickPhone();
}

/// [ContactPicker] over the in-house Android channel
/// (`android/app/src/main/kotlin/.../ContactPickerHandler.kt`).
class MethodChannelContactPicker implements ContactPicker {
  MethodChannelContactPicker({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.nordicledger.app/contact_picker';

  final MethodChannel _channel;

  @override
  Future<PickedContact?> pickPhone() async {
    final Object? reply;
    try {
      reply = await _channel.invokeMethod<Object?>('pickPhone');
    } on PlatformException catch (e) {
      throw ContactPickerException(_codeOf(e.code), e.message);
    } on MissingPluginException catch (e) {
      throw ContactPickerException(
        ContactPickerErrorCode.noActivity,
        e.message,
      );
    }
    if (reply == null) return null;
    if (reply is! Map) {
      throw ContactPickerException(
        ContactPickerErrorCode.invalidReply,
        'Expected a map, got ${reply.runtimeType}',
      );
    }
    final number = reply['number'];
    final name = reply['name'];
    if (number is! String || number.trim().isEmpty) {
      throw const ContactPickerException(
        ContactPickerErrorCode.invalidReply,
        'Missing number',
      );
    }
    if (name != null && name is! String) {
      throw const ContactPickerException(
        ContactPickerErrorCode.invalidReply,
        'Name is not a string',
      );
    }
    final trimmedName = (name as String?)?.trim();
    return PickedContact(
      name: trimmedName == null || trimmedName.isEmpty ? null : trimmedName,
      rawNumber: number,
    );
  }

  static ContactPickerErrorCode _codeOf(String code) => switch (code) {
    'no_activity' => ContactPickerErrorCode.noActivity,
    'query_failed' => ContactPickerErrorCode.queryFailed,
    _ => ContactPickerErrorCode.invalidReply,
  };
}

/// App-wide [ContactPicker]. Widget tests override it with a fake.
@Riverpod(keepAlive: true)
ContactPicker contactPicker(Ref ref) => MethodChannelContactPicker();
