/// Static Firestore path builders. Every tenant path is under
/// `companies/{cid}`; never build paths by hand elsewhere.
abstract final class FirestorePaths {
  // Top level.
  static const String companiesCollection = 'companies';
  static const String invitesCollection = 'invites';
  static const String usersCollection = 'users';
  static const String userSettingsCollection = 'user_settings';

  static String company(String cid) => '$companiesCollection/$cid';

  static String members(String cid) => '${company(cid)}/members';
  static String member(String cid, String uid) => '${members(cid)}/$uid';

  static String borrowers(String cid) => '${company(cid)}/borrowers';
  static String borrower(String cid, String borrowerId) =>
      '${borrowers(cid)}/$borrowerId';

  static String contracts(String cid) => '${company(cid)}/contracts';
  static String contract(String cid, String contractId) =>
      '${contracts(cid)}/$contractId';

  /// Onboarding sync lists: one doc per onboarded contract (doc id =
  /// contract id) holding the payments written after batch 1.
  static String onboardingQueues(String cid) =>
      '${company(cid)}/onboardingQueues';
  static String onboardingQueue(String cid, String contractId) =>
      '${onboardingQueues(cid)}/$contractId';

  static String installments(String cid) => '${company(cid)}/installments';
  static String installment(String cid, String installmentId) =>
      '${installments(cid)}/$installmentId';

  static String transactions(String cid) => '${company(cid)}/transactions';
  static String transaction(String cid, String txId) =>
      '${transactions(cid)}/$txId';

  /// Owner actions on interest loans (Sprint 11): append-only, immutable.
  static String contractEvents(String cid) => '${company(cid)}/contractEvents';
  static String contractEvent(String cid, String eventId) =>
      '${contractEvents(cid)}/$eventId';

  /// Promises to pay (Sprint 12): append-only, immutable; a withdrawal is
  /// a second doc. Outcomes are derived by `promise_overlay.dart`.
  static String promises(String cid) => '${company(cid)}/promises';
  static String promise(String cid, String promiseId) =>
      '${promises(cid)}/$promiseId';

  /// Vault (2026-12-17 run): owner only. One settings doc (id `main`).
  static const String vaultSettingsId = 'main';
  static String vaultSettingsCollection(String cid) =>
      '${company(cid)}/vaultSettings';
  static String vaultSettings(String cid) =>
      '${vaultSettingsCollection(cid)}/$vaultSettingsId';

  /// Cash (id `cash`) and bank accounts; never deleted.
  static String vaultAccounts(String cid) => '${company(cid)}/vaultAccounts';
  static String vaultAccount(String cid, String accountId) =>
      '${vaultAccounts(cid)}/$accountId';

  /// Money entries: create only. A reversal's id is `rev-<originalId>`.
  static String vaultEntries(String cid) => '${company(cid)}/vaultEntries';
  static String vaultEntry(String cid, String entryId) =>
      '${vaultEntries(cid)}/$entryId';

  /// Capital lenders.
  static String vaultLenders(String cid) => '${company(cid)}/vaultLenders';
  static String vaultLender(String cid, String lenderId) =>
      '${vaultLenders(cid)}/$lenderId';

  /// Custom expense categories (presets are code constants).
  static String vaultCategories(String cid) =>
      '${company(cid)}/vaultCategories';
  static String vaultCategory(String cid, String categoryId) =>
      '${vaultCategories(cid)}/$categoryId';

  /// Append-only audit feed (Sprint 9b): one doc per user action.
  static String activity(String cid) => '${company(cid)}/activity';
  static String activityDoc(String cid, String activityId) =>
      '${activity(cid)}/$activityId';

  /// Attachment metadata (Sprint 10): one flat company collection.
  static String attachments(String cid) => '${company(cid)}/attachments';
  static String attachment(String cid, String attachmentId) =>
      '${attachments(cid)}/$attachmentId';

  /// The Cloud Storage object of an attachment (no extension; the content
  /// type is in the object metadata). Same shape as the doc path.
  static String attachmentStoragePath(String cid, String attachmentId) =>
      'companies/$cid/attachments/$attachmentId';

  static String invite(String code) => '$invitesCollection/$code';

  static String user(String uid) => '$usersCollection/$uid';
  static String memberships(String uid) => '${user(uid)}/memberships';
  static String membership(String uid, String cid) =>
      '${memberships(uid)}/$cid';

  static String userSettings(String uid) => '$userSettingsCollection/$uid';
}
