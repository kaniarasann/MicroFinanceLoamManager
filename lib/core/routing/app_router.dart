import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/activity/presentation/screens/activity_screen.dart';
import '../../features/auth/application/session_controller.dart';
import '../../features/auth/presentation/screens/mpin_setup_screen.dart';
import '../../features/auth/presentation/screens/mpin_unlock_screen.dart';
import '../../features/auth/presentation/screens/sign_in_screen.dart';
import '../../features/borrowers/presentation/screens/borrower_profile_screen.dart';
import '../../features/company/application/company_providers.dart';
import '../../domain/models/enums.dart';
import '../../features/contracts/presentation/screens/contract_detail_screen.dart';
import '../../features/payments/presentation/screens/record_payment_sheet.dart';
import '../../features/rollover/presentation/screens/rollover_screen.dart';
import '../../features/contracts/presentation/screens/create_contract_screen.dart';
import '../../features/contracts/presentation/screens/onboard_contract_screen.dart';
import '../../features/company/presentation/members_screen.dart';
import '../../features/dashboard/presentation/screens/home_screen.dart';
import '../../features/notifications/application/notification_providers.dart';
import '../../features/overdue/presentation/screens/overdue_screen.dart';
import '../../features/reports/presentation/screens/reports_screen.dart';
import '../../features/onboarding/application/onboarding_providers.dart';
import '../../features/onboarding/presentation/screens/join_company_screen.dart';
import '../../features/onboarding/presentation/screens/register_company_screen.dart';
import '../../features/settings/presentation/screens/change_mpin_screen.dart';
import '../../features/settings/presentation/screens/delete_account_screen.dart';
import '../../features/settings/presentation/screens/legal_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/timeline/presentation/screens/contract_timeline_screen.dart';
import '../../features/vault/presentation/screens/lenders_screen.dart';
import '../../features/vault/presentation/screens/vault_home_screen.dart';
import '../../features/vault/presentation/widgets/lender_entry_sheet.dart'
    show lenderInterestPage;
import '../../features/vault/presentation/screens/vault_set_up_screen.dart';
import '../../features/vault/presentation/screens/vault_settings_screen.dart';
import '../validation/onboarding_validators.dart';
import 'resume_point.dart';
import 'resume_providers.dart';

part 'app_router.g.dart';

abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String signIn = '/sign-in';
  static const String mpinSetup = '/mpin/setup';
  static const String mpin = '/mpin';
  static const String home = '/home';

  /// Shell tabs: `/home?tab=…`.
  static const String tabParam = 'tab';
  static String homeTab(String tab) => '$home?$tabParam=$tab';

  /// Dashboard scrolled to Due Today (daily digest notification).
  static const String dueToday = '$home?$tabParam=today';

  /// More tab of the shell (the hub that replaced Settings).
  static const String more = '$home?$tabParam=more';

  /// Alias of [more], kept so existing `context.go` calls, deep links and
  /// payloads that name the old Settings tab still land (HomeScreen maps
  /// `tab=settings` to the More tab).
  static const String settings = '$home?$tabParam=settings';

  /// App settings (security, notifications, sync, about), pushed from More.
  /// `?section=` scrolls to a group, see [appSettingsAt].
  static const String appSettings = '/settings/app';

  /// Query parameter of [appSettings] naming the group to scroll to.
  static const String sectionParam = 'section';

  /// [appSettings] scrolled to [section] (`notifications` or `sync`).
  static String appSettingsAt(String section) =>
      '$appSettings?$sectionParam=${Uri.encodeQueryComponent(section)}';

  /// Members & invites (Settings → Company).
  static const String members = '/settings/members';

  /// Change MPIN (Settings → Security).
  static const String changeMpin = '/settings/mpin';

  /// Delete account (Settings → Account).
  static const String deleteAccount = '/settings/delete-account';

  /// Overdue tracker (dashboard; overdue-nudge notification).
  static const String overdue = '/overdue';

  /// Reports (Sprint 9d): owner only, see [reportsRedirect].
  static const String reports = '/reports';

  /// Recent activity feed (owners only; header bell).
  static const String activity = '/activity';

  /// The Vault (2026-12-17 run): owners only, see [vaultRedirect].
  static const String vault = '/vault';

  /// Set up the Vault (pushed from the Vault home before set-up).
  static const String vaultSetup = '$vault/setup';

  /// Vault settings (accounts, default bank, start date, opening capital,
  /// categories), pushed from the Vault home's "Manage".
  static const String vaultSettings = '$vault/settings';

  /// Capital lenders (owners only): the list, a lender (compact windows;
  /// expanded windows show it in the list-detail split) and its Record
  /// interest form (the lender-interest notification opens it).
  static const String vaultLenders = '$vault/lenders';
  static String vaultLender(String id) =>
      '$vaultLenders/${Uri.encodeComponent(id)}';
  static String vaultLenderInterest(String id) => '${vaultLender(id)}/interest';

  /// In-app routes reachable once a company is ready.
  static const Set<String> companyShell = <String>{
    home,
    appSettings,
    members,
    changeMpin,
    deleteAccount,
    overdue,
    reports,
    activity,
    vault,
  };

  /// Privacy policy and terms: reachable in every auth stage (sign-in and
  /// MPIN screens link to them).
  static const String privacy = '/legal/privacy';
  static const String terms = '/legal/terms';
  static const Set<String> legal = <String>{privacy, terms};

  /// Borrower profile (compact windows; tablets show it in the split view).
  static const String borrowers = '/borrowers';
  static String borrower(String id) => '$borrowers/${Uri.encodeComponent(id)}';

  /// Contracts: create, detail, record payment (sheet / dialog) and
  /// rollover (owner only).
  static const String contracts = '/contracts';
  static const String newContractPath = '$contracts/new';
  static String newContract({String? borrowerId}) => borrowerId == null
      ? newContractPath
      : '$newContractPath?borrowerId=${Uri.encodeQueryComponent(borrowerId)}';

  /// Onboard an existing loan (owner only). Declared before
  /// `/contracts/:id`, like [newContractPath].
  static const String onboardContractPath = '$contracts/onboard';
  static String onboardContract({String? borrowerId}) => borrowerId == null
      ? onboardContractPath
      : '$onboardContractPath?borrowerId=${Uri.encodeQueryComponent(borrowerId)}';
  static String contract(String id) => '$contracts/${Uri.encodeComponent(id)}';
  static String recordPayment(String id) => '${contract(id)}/pay';
  static String rollover(String id) => '${contract(id)}/rollover';

  /// The loan timeline, full screen (compact / medium windows; expanded
  /// windows show it in the loan detail's right pane).
  static String contractTimeline(String id) => '${contract(id)}/timeline';

  /// Whether [path] is inside the company shell (static or parameterised).
  static bool inCompanyShell(String path) =>
      companyShell.contains(path) ||
      path.startsWith('$borrowers/') ||
      path.startsWith('$contracts/') ||
      path.startsWith('$vault/');

  /// Whether [location] is a place a notification may open: Due Today,
  /// the overdue tracker, a contract's Record Payment or a Vault lender's
  /// Record interest (owner only; [vaultRedirect] still guards it). Anything
  /// else in a payload is ignored.
  ///
  /// A target may carry the company it was planned for as `c={cid}` (see
  /// [withCompany]); any other extra query parameter is refused.
  static bool isNotificationTarget(String location) {
    final uri = Uri.tryParse(location);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return false;
    if (uri.queryParameters.containsKey(companyParam) &&
        (uri.queryParameters[companyParam] ?? '').isEmpty) {
      return false;
    }
    final base = withoutCompany(location);
    if (base == dueToday || base == overdue) return true;
    final b = Uri.parse(base);
    final s = b.pathSegments;
    if (b.hasQuery) return false;
    if (s.length == 4) {
      return '/${s[0]}/${s[1]}' == vaultLenders &&
          s[2].isNotEmpty &&
          s[3] == 'interest';
    }
    return s.length == 3 &&
        '/${s[0]}' == contracts &&
        s[1].isNotEmpty &&
        s[1] != 'new' &&
        s[1] != 'onboard' &&
        s[2] == 'pay';
  }

  /// Query parameter naming the company a notification was planned for.
  static const String companyParam = 'c';

  /// [location] with `c=$cid` appended.
  static String withCompany(String location, String cid) {
    final sep = location.contains('?') ? '&' : '?';
    return '$location$sep$companyParam=${Uri.encodeQueryComponent(cid)}';
  }

  /// The `c=` company of a notification location, or null.
  static String? companyOf(String location) =>
      Uri.tryParse(location)?.queryParameters[companyParam];

  /// [location] without its `c=` parameter.
  static String withoutCompany(String location) {
    final uri = Uri.parse(location);
    if (!uri.queryParameters.containsKey(companyParam)) return location;
    final rest = <String, String>{...uri.queryParameters}..remove(companyParam);
    final path = uri.path;
    if (rest.isEmpty) return path;
    return Uri(path: path, queryParameters: rest).toString();
  }

  static const String onboardingRegister = '/onboarding/register';
  static const String onboardingJoin = '/onboarding/join';

  /// Deep link `/join?code=XXXXXX` (`nordicledger://app/join?code=…`).
  static const String joinLink = '/join';

  /// Routes that only make sense before the session is unlocked.
  static const Set<String> gate = <String>{splash, signIn, mpinSetup, mpin};

  static const Set<String> onboarding = <String>{
    onboardingRegister,
    onboardingJoin,
  };

  /// `/onboarding/join`, with `?code=` when [code] is a valid invite code.
  static String joinWithCode(String? code) {
    final c = code?.trim().toUpperCase();
    return c != null && InviteCode.isValid(c)
        ? '$onboardingJoin?code=$c'
        : onboardingJoin;
  }
}

/// Pure redirect rule (unit-tested). Returns the location to go to, or null
/// to stay on [uri].
///
/// 1. Auth stages pin the user to splash / sign-in / MPIN setup / MPIN.
/// 2. Unlocked:
///    - `/join?code=` → `/onboarding/join?code=`;
///    - a [pendingInviteCode] (deep link received while locked, or Play
///      install referrer) → the join screen;
///    - company loading → splash (onboarding screens stay put);
///    - no company → `/onboarding/register` (join is allowed too);
///    - company ready → [resumeTo] (the screen the auto-lock left, see
///      [ResumePoint]) for gate locations when there is one, else `/home`
///      for gate / unknown locations. Onboarding stays reachable ("Join
///      another company").
String? appRedirect({
  required AuthStage stage,
  required CompanyGate company,
  required Uri uri,
  String? pendingInviteCode,
  String? resumeTo,
}) {
  final path = uri.path;
  if (AppRoutes.legal.contains(path)) return null;
  final target = switch (stage) {
    AuthStage.loading => AppRoutes.splash,
    AuthStage.signedOut => AppRoutes.signIn,
    AuthStage.needsMpinSetup => AppRoutes.mpinSetup,
    AuthStage.locked => AppRoutes.mpin,
    AuthStage.unlocked => null,
  };
  if (target != null) return path == target ? null : target;

  if (path == AppRoutes.joinLink) {
    return AppRoutes.joinWithCode(uri.queryParameters['code']);
  }
  final onboarding = AppRoutes.onboarding.contains(path);
  if (pendingInviteCode != null && path != AppRoutes.onboardingJoin) {
    return AppRoutes.joinWithCode(pendingInviteCode);
  }
  switch (company) {
    case CompanyGate.loading:
      return onboarding || path == AppRoutes.splash ? null : AppRoutes.splash;
    case CompanyGate.none:
      // Account deletion must stay reachable without a company (Play
      // account-deletion policy); legal pages are allowed above.
      if (onboarding || path == AppRoutes.deleteAccount) return null;
      return AppRoutes.onboardingRegister;
    case CompanyGate.ready:
      if (onboarding || AppRoutes.inCompanyShell(path)) return null;
      if (resumeTo != null && AppRoutes.gate.contains(path)) return resumeTo;
      return AppRoutes.home;
  }
}

/// Where to go when the company gate changes from [previous] to [next]
/// while the user is on [path], or null to stay.
///
/// [appRedirect] keeps onboarding screens reachable once a company is ready
/// (for "Join another company"). But a user sent to Register because their
/// memberships had not loaded yet (first sign-in while the backend was
/// unreachable: the empty cache reads as "no company") must not be left
/// there when the memberships arrive. They could register a duplicate
/// company. So a gate that becomes ready while on Register goes home.
String? companyArrivedRedirect(
  CompanyGate? previous,
  CompanyGate next,
  String path,
) {
  if (next != CompanyGate.ready || previous == CompanyGate.ready) return null;
  return path == AppRoutes.onboardingRegister ? AppRoutes.home : null;
}

/// `/reports` guard: anyone but an owner goes home. A role that is not
/// known yet (null) is sent home too; Reports is only opened from Settings,
/// after the role has loaded.
String? reportsRedirect(Role? role) =>
    role == Role.owner ? null : AppRoutes.home;

/// `/vault/**` guard (A-1): anyone but an owner goes home. A role that is
/// not known yet (null) is sent home too; the Vault is only opened from the
/// dashboard or Settings, after the role has loaded.
String? vaultRedirect(Role? role) => role == Role.owner ? null : AppRoutes.home;

/// Auth-only view of [appRedirect] for a user whose company is ready (kept
/// for the Sprint 3 redirect tests).
String? authRedirect(AuthStage stage, String location) => appRedirect(
  stage: stage,
  company: CompanyGate.ready,
  uri: Uri.parse(location),
);

/// Saves where the user is when an unlocked session auto-locks, and drops
/// it when the session ends (sign-out, Forgot MPIN, MPIN set-up). A lock on
/// a cold start (loading → locked) saves nothing: that unlock opens Today.
void _trackResumePoint(
  Ref ref,
  GoRouter router,
  AuthStage? previous,
  AuthStage next,
) {
  final store = ref.read(resumePointStoreProvider.notifier);
  switch (next) {
    case AuthStage.locked when previous == AuthStage.unlocked:
      final config = router.routerDelegate.currentConfiguration;
      store.save(
        resumePointFor(
          companyId: ref.read(activeCompanyIdProvider).value,
          base: config.uri,
          pushed: <Uri>[
            for (final m in config.matches)
              if (m is ImperativeRouteMatch) m.matches.uri,
          ],
          homeTab: ref.read(shellTabTrackerProvider).tab,
        ),
      );
    case AuthStage.loading:
    case AuthStage.signedOut:
    case AuthStage.needsMpinSetup:
      store.clear();
    case AuthStage.locked:
    case AuthStage.unlocked:
      break;
  }
}

/// Re-runs the redirect when the auth stage, company gate or pending invite
/// code changes.
class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// App router.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final refresh = _RouterRefresh();
  late final GoRouter router;
  ref
    ..listen<AuthStage>(
      sessionControllerProvider.select((SessionState s) => s.stage),
      (AuthStage? previous, AuthStage next) {
        // Before the redirect replaces the screen with the MPIN pad.
        _trackResumePoint(ref, router, previous, next);
        refresh.ping();
      },
    )
    ..listen<CompanyGate>(companyGateProvider, (
      CompanyGate? previous,
      CompanyGate next,
    ) {
      refresh.ping();
      final to = companyArrivedRedirect(
        previous,
        next,
        router.routeInformationProvider.value.uri.path,
      );
      if (to != null) router.go(to);
    })
    ..listen<String?>(pendingInviteCodeProvider, (_, _) => refresh.ping());

  String? redirect(BuildContext context, GoRouterState state) {
    final stage = ref.read(sessionControllerProvider).stage;
    final uri = state.uri;
    // A join link that arrives before unlock: keep the code for later.
    if (uri.path == AppRoutes.joinLink && stage != AuthStage.unlocked) {
      final code = uri.queryParameters['code'];
      Future<void>.microtask(
        () => ref.read(pendingInviteCodeProvider.notifier).offer(code),
      );
    }
    // A notification waiting to open wins: it opens over Today.
    final resume =
        stage == AuthStage.unlocked && ref.read(pendingDeepLinkProvider) == null
        ? resumableIn(
            ref.read(resumePointStoreProvider),
            ref.read(activeCompanyIdProvider).value,
          )
        : null;
    return appRedirect(
      stage: stage,
      company: ref.read(companyGateProvider),
      uri: uri,
      pendingInviteCode: ref.read(pendingInviteCodeProvider),
      resumeTo: resume?.base,
    );
  }

  router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: redirect,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splash,
        builder: (BuildContext context, GoRouterState state) =>
            const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (BuildContext context, GoRouterState state) =>
            const SignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.mpinSetup,
        builder: (BuildContext context, GoRouterState state) =>
            const MpinSetupScreen(),
      ),
      GoRoute(
        path: AppRoutes.mpin,
        builder: (BuildContext context, GoRouterState state) =>
            const MpinUnlockScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboardingRegister,
        builder: (BuildContext context, GoRouterState state) =>
            const RegisterCompanyScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboardingJoin,
        builder: (BuildContext context, GoRouterState state) =>
            JoinCompanyScreen(initialCode: state.uri.queryParameters['code']),
      ),
      // Always redirected (see appRedirect); declared so the link matches.
      GoRoute(
        path: AppRoutes.joinLink,
        redirect: (BuildContext context, GoRouterState state) =>
            AppRoutes.joinWithCode(state.uri.queryParameters['code']),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (BuildContext context, GoRouterState state) => HomeScreen(
          initialTab: state.uri.queryParameters[AppRoutes.tabParam],
        ),
      ),
      GoRoute(
        path: '${AppRoutes.borrowers}/:id',
        builder: (BuildContext context, GoRouterState state) =>
            BorrowerProfileScreen(borrowerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.newContractPath,
        // Owner only (the rules enforce it too); collectors go home.
        redirect: (BuildContext context, GoRouterState state) =>
            ref.read(currentRoleProvider) == Role.collector
            ? AppRoutes.home
            : null,
        builder: (BuildContext context, GoRouterState state) =>
            CreateContractScreen(
              borrowerId: state.uri.queryParameters['borrowerId'],
            ),
      ),
      GoRoute(
        path: AppRoutes.onboardContractPath,
        // Owner only (the rules enforce it too). No redirect: the screen
        // tells a collector "Only owners can onboard loans." and leaves.
        builder: (BuildContext context, GoRouterState state) =>
            OnboardContractScreen(
              borrowerId: state.uri.queryParameters['borrowerId'],
            ),
      ),
      GoRoute(
        path: '${AppRoutes.contracts}/:id',
        builder: (BuildContext context, GoRouterState state) =>
            ContractDetailScreen(contractId: state.pathParameters['id']!),
        routes: <RouteBase>[
          GoRoute(
            path: 'pay',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                recordPaymentPage(state),
          ),
          GoRoute(
            path: 'rollover',
            // Owner only (the rules enforce it too); collectors go back.
            redirect: (BuildContext context, GoRouterState state) =>
                ref.read(currentRoleProvider) == Role.collector
                ? AppRoutes.contract(state.pathParameters['id']!)
                : null,
            builder: (BuildContext context, GoRouterState state) =>
                RolloverScreen(contractId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'timeline',
            // Owners and collectors (C-3), like the loan detail.
            builder: (BuildContext context, GoRouterState state) =>
                ContractTimelineScreen(contractId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.overdue,
        builder: (BuildContext context, GoRouterState state) =>
            const OverdueScreen(),
      ),
      GoRoute(
        path: AppRoutes.reports,
        // Owner only (an app gate: collectors can read the ledger, so no
        // rule can block their queries without breaking their screens).
        redirect: (BuildContext context, GoRouterState state) =>
            reportsRedirect(ref.read(currentRoleProvider)),
        builder: (BuildContext context, GoRouterState state) =>
            const ReportsScreen(),
      ),
      GoRoute(
        path: AppRoutes.activity,
        // Owner only (the rules deny collectors' reads too); collectors go
        // home.
        redirect: (BuildContext context, GoRouterState state) =>
            ref.read(currentRoleProvider) == Role.collector
            ? AppRoutes.home
            : null,
        builder: (BuildContext context, GoRouterState state) =>
            const ActivityScreen(),
      ),
      GoRoute(
        path: AppRoutes.vault,
        // Owner only (the rules deny collectors every Vault read too).
        redirect: (BuildContext context, GoRouterState state) =>
            vaultRedirect(ref.read(currentRoleProvider)),
        builder: (BuildContext context, GoRouterState state) =>
            const VaultHomeScreen(),
        routes: <RouteBase>[
          GoRoute(
            path: 'setup',
            redirect: (BuildContext context, GoRouterState state) =>
                vaultRedirect(ref.read(currentRoleProvider)),
            builder: (BuildContext context, GoRouterState state) =>
                const VaultSetUpScreen(),
          ),
          GoRoute(
            path: 'settings',
            redirect: (BuildContext context, GoRouterState state) =>
                vaultRedirect(ref.read(currentRoleProvider)),
            builder: (BuildContext context, GoRouterState state) =>
                const VaultSettingsScreen(),
          ),
          GoRoute(
            path: 'lenders',
            redirect: (BuildContext context, GoRouterState state) =>
                vaultRedirect(ref.read(currentRoleProvider)),
            builder: (BuildContext context, GoRouterState state) =>
                const LendersScreen(),
            routes: <RouteBase>[
              GoRoute(
                path: ':id',
                redirect: (BuildContext context, GoRouterState state) =>
                    vaultRedirect(ref.read(currentRoleProvider)),
                builder: (BuildContext context, GoRouterState state) =>
                    LendersScreen(lenderId: state.pathParameters['id']),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'interest',
                    redirect: (BuildContext context, GoRouterState state) =>
                        vaultRedirect(ref.read(currentRoleProvider)),
                    pageBuilder: (BuildContext context, GoRouterState state) =>
                        lenderInterestPage(state),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.appSettings,
        builder: (BuildContext context, GoRouterState state) => SettingsScreen(
          section: state.uri.queryParameters[AppRoutes.sectionParam],
        ),
      ),
      GoRoute(
        path: AppRoutes.members,
        builder: (BuildContext context, GoRouterState state) =>
            const MembersScreen(),
      ),
      GoRoute(
        path: AppRoutes.changeMpin,
        builder: (BuildContext context, GoRouterState state) =>
            const ChangeMpinScreen(),
      ),
      GoRoute(
        path: AppRoutes.deleteAccount,
        builder: (BuildContext context, GoRouterState state) =>
            const DeleteAccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        builder: (BuildContext context, GoRouterState state) =>
            const LegalScreen(document: LegalDocument.privacy),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (BuildContext context, GoRouterState state) =>
            const LegalScreen(document: LegalDocument.terms),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
}
