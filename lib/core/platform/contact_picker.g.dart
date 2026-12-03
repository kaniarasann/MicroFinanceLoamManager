// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'contact_picker.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// App-wide [ContactPicker]. Widget tests override it with a fake.

@ProviderFor(contactPicker)
final contactPickerProvider = ContactPickerProvider._();

/// App-wide [ContactPicker]. Widget tests override it with a fake.

final class ContactPickerProvider
    extends $FunctionalProvider<ContactPicker, ContactPicker, ContactPicker>
    with $Provider<ContactPicker> {
  /// App-wide [ContactPicker]. Widget tests override it with a fake.
  ContactPickerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contactPickerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contactPickerHash();

  @$internal
  @override
  $ProviderElement<ContactPicker> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ContactPicker create(Ref ref) {
    return contactPicker(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContactPicker value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContactPicker>(value),
    );
  }
}

String _$contactPickerHash() => r'6f0723ac27004d9ae61d41e8736b4fa5ccb28165';
