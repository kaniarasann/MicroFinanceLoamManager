import 'package:freezed_annotation/freezed_annotation.dart';

part 'borrower_phone.freezed.dart';
part 'borrower_phone.g.dart';

/// One extra number of a borrower (a spouse's, a shop's), stored in the
/// optional `otherPhones` list on the borrower doc as
/// `{e164: '+919845012890', label: 'Shop'}`. [label] is omitted when null.
@freezed
abstract class BorrowerPhone with _$BorrowerPhone {
  const factory BorrowerPhone({
    /// `+91` E.164 (`+919845012890`).
    required String e164,

    /// Trimmed, at most 30 characters; null (omitted) when blank.
    @JsonKey(includeIfNull: false) String? label,
  }) = _BorrowerPhone;

  factory BorrowerPhone.fromJson(Map<String, dynamic> json) =>
      _$BorrowerPhoneFromJson(json);
}
