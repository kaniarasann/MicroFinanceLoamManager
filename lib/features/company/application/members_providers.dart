import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/time/clock_provider.dart';
import '../../../domain/models/models.dart';
import '../../auth/application/device_id_provider.dart';
import '../../contracts/application/contract_providers.dart'
    show readActivityActor;
import '../../onboarding/application/onboarding_providers.dart';
import '../data/invite_share_service.dart';
import '../data/members_repository.dart';
import 'company_providers.dart';

part 'members_providers.g.dart';

@Riverpod(keepAlive: true)
MembersRepository membersRepository(Ref ref) =>
    MembersRepository(
      firestore: ref.watch(firestoreProvider),
      clock: ref.watch(clockProvider),
    );

@Riverpod(keepAlive: true)
InviteShareService inviteShareService(Ref ref) => InviteShareService();

/// The active company's members (owners first, then by name).
@riverpod
Stream<List<Member>> companyMembers(Ref ref) {
  final repo = ref.watch(membersRepositoryProvider);
  return watchCompanyScoped<List<Member>>(
    ref,
    label: 'members',
    none: const <Member>[],
    attach: repo.watchMembers,
  );
}

/// The active company's pending invites. Owners only: collectors are not
/// allowed to list invites, so they get an empty list without a query.
@riverpod
Stream<List<Invite>> pendingInvites(Ref ref) {
  if (ref.watch(currentRoleProvider) != Role.owner) {
    return Stream<List<Invite>>.value(const <Invite>[]);
  }
  final repo = ref.watch(inviteRepositoryProvider);
  return watchCompanyScoped<List<Invite>>(
    ref,
    label: 'pending invites',
    none: const <Invite>[],
    attach: repo.watchPendingInvites,
  );
}

/// `companies/{active}.ownerUids` (empty until the company loads).
@riverpod
List<String> activeOwnerUids(Ref ref) =>
    ref.watch(activeCompanyProvider).value?.ownerUids ?? const <String>[];

/// Members & invites use-cases for the active company (owner).
@Riverpod(keepAlive: true)
MembersActions membersActions(Ref ref) => MembersActions(ref);

class MembersActions {
  MembersActions(this._ref);

  final Ref _ref;

  String get _uid {
    final uid = _ref.read(currentUidProvider);
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  String get _cid {
    final cid = _ref.read(activeCompanyIdProvider).value;
    if (cid == null) throw StateError('No active company');
    return cid;
  }

  Future<String> get _deviceId => _ref.read(deviceIdProvider.future);

  Future<Invite> createInvite({
    required String inviteeName,
    required String inviteePhone,
    required Role role,
  }) async {
    final cid = _cid;
    final uid = _uid;
    final device = await _deviceId;
    return _ref
        .read(inviteRepositoryProvider)
        .createInvite(
          cid: cid,
          uid: uid,
          inviteeName: inviteeName,
          inviteePhoneE164: inviteePhone,
          role: role,
          deviceId: device,
        );
  }

  Future<void> revokeInvite(Invite invite) async {
    final actor = await readActivityActor(_ref);
    await _ref
        .read(inviteRepositoryProvider)
        .revokeInvite(invite, actor: actor);
  }

  Future<Invite> resendInvite(Invite invite) async {
    final uid = _uid;
    final device = await _deviceId;
    return _ref
        .read(inviteRepositoryProvider)
        .resendInvite(invite, uid: uid, deviceId: device);
  }

  Future<void> changeRole(String uid, Role role) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    await _ref
        .read(membersRepositoryProvider)
        .changeRole(cid, uid, role, actor: actor);
  }

  /// Owner only (Task 31): renames the active company. Returns false when
  /// the trimmed name is unchanged (nothing written). Throws
  /// `ValidationFailure` outside 2–80 characters.
  Future<bool> renameCompany(String name) async {
    final cid = _cid;
    final before = _ref.read(activeCompanyNameProvider) ?? '';
    final actor = await readActivityActor(_ref);
    return _ref
        .read(companyRepositoryProvider)
        .renameCompany(cid: cid, before: before, name: name, actor: actor);
  }

  Future<void> removeMember(String uid) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    await _ref
        .read(membersRepositoryProvider)
        .removeMember(cid, uid, actor: actor);
  }
}
