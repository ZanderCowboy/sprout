import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sprout/core/error/error.dart';
import 'package:sprout/core/storage/hive_adapters.dart';
import 'package:sprout/core/user/user_context.dart';
import 'package:sprout/features/accounts/data/local/account_hive_model.dart';
import 'package:sprout/features/auth/application/auth_service.dart';
import 'package:sprout/features/auth/application/auth_service_impl.dart';
import 'package:sprout/features/auth/domain/auth_user.dart';
import 'package:sprout/features/budget/data/local/models/budget_group_hive_model.dart';
import 'package:sprout/features/goals/data/local/models/goal_hive_model.dart';
import 'package:sprout/features/sync/data/pending_sync_queue.dart';
import 'package:sprout/features/sync/export.dart';
import 'package:sprout/features/transactions/data/local/pending_sync_hive_model.dart';
import 'package:sprout/features/transactions/data/local/transaction_hive_model.dart';

import '../mocks/mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<AccountHiveModel> accountsBox;
  late Box<GoalHiveModel> goalsBox;
  late Box<BudgetGroupHiveModel> budgetGroupsBox;
  late Box<TransactionHiveModel> transactionsBox;
  late Box<PendingSyncHiveModel> pendingBox;
  late Box<dynamic> settingsBox;
  late FakeAuthRepository fakeAuth;
  late FakeLocalSessionCleaner sessionCleaner;
  late UserContext userContext;
  late AuthService authService;
  var flushCalls = 0;
  var pullCalls = 0;

  AuthServiceImpl buildAuthService({
    Future<void> Function(String, {String? email, String? displayName})?
    logInPurchases,
    Future<void> Function({String? email, String? displayName})?
    setPurchasesAttributes,
    Future<void> Function()? logOutPurchases,
  }) {
    return AuthServiceImpl(
      authRepository: fakeAuth,
      userContext: userContext,
      localSessionCleaner: sessionCleaner,
      analyticsService: FakeAnalyticsService(),
      flushPending: () async {
        flushCalls++;
      },
      pullRemote: () async {
        pullCalls++;
      },
      logInPurchases: logInPurchases,
      setPurchasesAttributes: setPurchasesAttributes,
      logOutPurchases: logOutPurchases,
    );
  }

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('sprout_auth_service_');
    Hive.init(tempDir.path);
    registerHiveAdapters();
  });

  setUp(() async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    accountsBox = await Hive.openBox<AccountHiveModel>('accounts_$stamp');
    goalsBox = await Hive.openBox<GoalHiveModel>('goals_$stamp');
    budgetGroupsBox = await Hive.openBox<BudgetGroupHiveModel>('budget_$stamp');
    transactionsBox = await Hive.openBox<TransactionHiveModel>('tx_$stamp');
    pendingBox = await Hive.openBox<PendingSyncHiveModel>('pending_$stamp');
    settingsBox = await Hive.openBox<dynamic>('settings_$stamp');
    fakeAuth = FakeAuthRepository();
    sessionCleaner = FakeLocalSessionCleaner(
      onClear: () async {
        await accountsBox.clear();
        await goalsBox.clear();
        await budgetGroupsBox.clear();
        await transactionsBox.clear();
        await pendingBox.clear();
      },
    );
    userContext = UserContext(settingsBox);
    flushCalls = 0;
    pullCalls = 0;
    authService = buildAuthService();
  });

  tearDown(() async {
    await fakeAuth.dispose();
    await accountsBox.deleteFromDisk();
    await goalsBox.deleteFromDisk();
    await budgetGroupsBox.deleteFromDisk();
    await transactionsBox.deleteFromDisk();
    await pendingBox.deleteFromDisk();
    await settingsBox.deleteFromDisk();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('first sign-in clears leftover local then pull', () async {
    final localUid = await userContext.resolveUserId();
    final now = DateTime.now().millisecondsSinceEpoch;
    await accountsBox.put(
      'a1',
      AccountHiveModel(
        id: 'a1',
        userId: localUid,
        name: 'Cash',
        color: 1,
        createdAtMillis: now,
        updatedAtMillis: now,
      ),
    );
    await PendingSyncQueue(
      pendingBox,
    ).enqueue(PendingSyncOperationType.upsertAccount, '{}');

    final user = await authService.verifyEmailOtp(
      email: 'guest@example.com',
      token: '123456',
    );

    expect(user.id, 'verified-uid');
    expect(accountsBox.isEmpty, isTrue);
    expect(pendingBox.isEmpty, isTrue);
    expect(userContext.cachedUserId, 'verified-uid');
    expect(userContext.lastVerifiedUserId, 'verified-uid');
    expect(flushCalls, 0);
    expect(pullCalls, 1);
  });

  test(
    'verified sign-in syncs RevenueCat identity when callback provided',
    () async {
      var logInCalls = 0;
      String? lastLogInUserId;

      String? lastEmail;
      String? lastDisplayName;
      final service = buildAuthService(
        logInPurchases: (userId, {email, displayName}) async {
          logInCalls++;
          lastLogInUserId = userId;
          lastEmail = email;
          lastDisplayName = displayName;
        },
      );

      await service.verifyEmailOtp(email: 'guest@example.com', token: '123456');

      expect(logInCalls, 1);
      expect(lastLogInUserId, 'verified-uid');
      expect(lastEmail, 'guest@example.com');
      // FakeAuthRepository verify default has no display name.
      expect(lastDisplayName, isNull);
    },
  );

  test(
    'updateDisplayName syncs RevenueCat attributes when callback provided',
    () async {
      var setCalls = 0;
      String? lastEmail;
      String? lastDisplayName;

      fakeAuth.setUser(
        const AuthUser(
          id: 'verified-uid',
          email: 'a@b.com',
          displayName: 'Old',
          isAnonymous: false,
        ),
      );

      final service = buildAuthService(
        setPurchasesAttributes: ({email, displayName}) async {
          setCalls++;
          lastEmail = email;
          lastDisplayName = displayName;
        },
      );

      final user = await service.updateDisplayName('Ada');

      expect(user.displayName, 'Ada');
      expect(setCalls, 1);
      expect(lastEmail, 'a@b.com');
      expect(lastDisplayName, 'Ada');
    },
  );

  test('verifyEmailOtp with display name updates metadata', () async {
    final user = await authService.verifyEmailOtp(
      email: 'guest@example.com',
      token: '123456',
      displayName: 'Ada',
    );

    expect(user.displayName, 'Ada');
    expect(fakeAuth.updateDisplayNameCalls, 1);
    expect(fakeAuth.lastDisplayName, 'Ada');
  });

  test('verifyEmailOtp skips blank display name', () async {
    await authService.verifyEmailOtp(
      email: 'guest@example.com',
      token: '123456',
      displayName: '  ',
    );

    expect(fakeAuth.updateDisplayNameCalls, 0);
  });

  test('same uid re-login only flush+pull', () async {
    await userContext.setActiveUserId('verified-uid');
    await userContext.markVerifiedUserId('verified-uid');
    final now = DateTime.now().millisecondsSinceEpoch;
    await accountsBox.put(
      'a1',
      AccountHiveModel(
        id: 'a1',
        userId: 'verified-uid',
        name: 'Cash',
        color: 1,
        createdAtMillis: now,
        updatedAtMillis: now,
      ),
    );

    await authService.verifyEmailOtp(
      email: 'same@example.com',
      token: '123456',
    );

    expect(accountsBox.length, 1);
    expect(accountsBox.get('a1')!.userId, 'verified-uid');
    expect(flushCalls, 1);
    expect(pullCalls, 1);
  });

  test('verified A to B clears local data then pull', () async {
    await userContext.setActiveUserId('user-a');
    await userContext.markVerifiedUserId('user-a');
    final now = DateTime.now().millisecondsSinceEpoch;
    await accountsBox.put(
      'a1',
      AccountHiveModel(
        id: 'a1',
        userId: 'user-a',
        name: 'Old',
        color: 1,
        createdAtMillis: now,
        updatedAtMillis: now,
      ),
    );
    await PendingSyncQueue(
      pendingBox,
    ).enqueue(PendingSyncOperationType.upsertAccount, '{}');

    fakeAuth.verifyOtpError = null;
    // Override default verify uid via setting user manually through custom flow.
    // Fake returns verified-uid; mark A as previous verified.
    await authService.bindAfterVerifiedSignIn(
      const AuthUser(id: 'user-b', email: 'b@example.com', isAnonymous: false),
    );

    expect(accountsBox.isEmpty, isTrue);
    expect(pendingBox.isEmpty, isTrue);
    expect(userContext.cachedUserId, 'user-b');
    expect(userContext.lastVerifiedUserId, 'user-b');
    expect(flushCalls, 0);
    expect(pullCalls, 1);
  });

  test('signOut clears session but keeps Hive rows', () async {
    await userContext.setActiveUserId('verified-uid');
    await userContext.markVerifiedUserId('verified-uid');
    fakeAuth.setUser(
      const AuthUser(id: 'verified-uid', email: 'a@b.com', isAnonymous: false),
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    await accountsBox.put(
      'a1',
      AccountHiveModel(
        id: 'a1',
        userId: 'verified-uid',
        name: 'Cash',
        color: 1,
        createdAtMillis: now,
        updatedAtMillis: now,
      ),
    );

    await authService.signOut();

    expect(fakeAuth.currentUser, isNull);
    expect(accountsBox.get('a1')!.userId, 'verified-uid');
    expect(userContext.cachedUserId, 'verified-uid');
  });

  test('signOut calls RevenueCat logout when callback provided', () async {
    var logOutCalls = 0;

    final service = buildAuthService(
      logOutPurchases: () async {
        logOutCalls++;
      },
    );

    await userContext.setActiveUserId('verified-uid');
    fakeAuth.setUser(
      const AuthUser(id: 'verified-uid', email: 'a@b.com', isAnonymous: false),
    );

    await service.signOut();

    expect(logOutCalls, 1);
    expect(fakeAuth.currentUser, isNull);
  });

  test(
    'deleteAccount RPCs then clears Hive and session, keeps intro',
    () async {
      await userContext.setActiveUserId('verified-uid');
      await userContext.markVerifiedUserId('verified-uid');
      await userContext.markIntroCompleted();
      fakeAuth.setUser(
        const AuthUser(
          id: 'verified-uid',
          email: 'a@b.com',
          isAnonymous: false,
        ),
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      await accountsBox.put(
        'a1',
        AccountHiveModel(
          id: 'a1',
          userId: 'verified-uid',
          name: 'Cash',
          color: 1,
          createdAtMillis: now,
          updatedAtMillis: now,
        ),
      );
      await PendingSyncQueue(
        pendingBox,
      ).enqueue(PendingSyncOperationType.upsertAccount, '{}');

      var purchasesLogOutCalls = 0;
      authService = buildAuthService(
        logOutPurchases: () async {
          purchasesLogOutCalls++;
        },
      );

      await authService.deleteAccount();

      expect(fakeAuth.deleteOwnAccountCalls, 1);
      expect(fakeAuth.signOutCalls, 1);
      expect(fakeAuth.currentUser, isNull);
      expect(accountsBox.isEmpty, isTrue);
      expect(pendingBox.isEmpty, isTrue);
      expect(userContext.introCompleted, isTrue);
      expect(purchasesLogOutCalls, 1);
    },
  );

  test('deleteAccount does not clear Hive when RPC fails', () async {
    await userContext.setActiveUserId('verified-uid');
    fakeAuth.setUser(
      const AuthUser(id: 'verified-uid', email: 'a@b.com', isAnonymous: false),
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    await accountsBox.put(
      'a1',
      AccountHiveModel(
        id: 'a1',
        userId: 'verified-uid',
        name: 'Cash',
        color: 1,
        createdAtMillis: now,
        updatedAtMillis: now,
      ),
    );
    fakeAuth.deleteOwnAccountError = const AuthAppException('Nope');

    await expectLater(
      authService.deleteAccount(),
      throwsA(isA<AuthAppException>()),
    );

    expect(fakeAuth.signOutCalls, 0);
    expect(accountsBox.get('a1')!.userId, 'verified-uid');
  });
}
