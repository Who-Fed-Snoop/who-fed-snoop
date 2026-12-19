import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/repositories/firestore_household_repository.dart';
import 'data/repositories/household_repository.dart';
import 'data/repositories/household_state_policy.dart';
import 'data/services/auth_account_service.dart';
import 'data/services/meal_reminder_service.dart';
import 'data/services/notification_prefs_store.dart';
import 'data/services/pack_session_store.dart';
import 'data/services/push_notification_service.dart';
import 'data/services/scoop_holder_store.dart';
import 'data/services/theme_mode_store.dart';
import 'data/services/widget_sync_service.dart';
import 'firebase_options.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/feeder/view_models/feeder_view_model.dart';
import 'ui/features/feeder/views/feeder_view.dart';

/// Pass `--dart-define=USE_FIREBASE_EMULATOR=true` to connect to local emulators
/// (`localhost:8080` and `localhost:9099`) at $0 cloud cost during development.
const bool _useFirebaseEmulator = bool.fromEnvironment(
  'USE_FIREBASE_EMULATOR',
  defaultValue: false,
);

/// Pass `--dart-define=USE_IN_MEMORY_REPO=true` to force offline Demo Mode.
const bool _forceInMemoryRepo = bool.fromEnvironment(
  'USE_IN_MEMORY_REPO',
  defaultValue: false,
);

String _resolveDemoMemberUid({
  required String? savedUid,
  required String? savedName,
}) {
  final trimmedUid = savedUid?.trim();
  if (trimmedUid != null && trimmedUid.isNotEmpty) return trimmedUid;
  return HouseholdStatePolicy.resolveInMemoryUidForName(
    savedName ?? '',
    fallback: HouseholdStatePolicy.keniUid,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ScoopHolderStore scoopHolderStore;
  ThemeModeStore themeModeStore;
  NotificationPrefsStore notificationPrefsStore;
  PackSessionStore packSessionStore;
  try {
    final prefs = await SharedPreferences.getInstance();
    scoopHolderStore = SharedPreferencesScoopHolderStore(prefs);
    themeModeStore = SharedPreferencesThemeModeStore(prefs);
    notificationPrefsStore = SharedPreferencesNotificationPrefsStore(prefs);
    packSessionStore = SharedPreferencesPackSessionStore(prefs);
  } on Object {
    scoopHolderStore = InMemoryScoopHolderStore();
    themeModeStore = InMemoryThemeModeStore();
    notificationPrefsStore = InMemoryNotificationPrefsStore();
    packSessionStore = InMemoryPackSessionStore();
  }

  final themeModeController = ThemeModeController(themeModeStore);
  final savedMemberName = scoopHolderStore.getMemberName();
  final savedMemberUid = scoopHolderStore.getMemberUid();
  final widgetSyncService = WidgetSyncService(
    useEmulator: _useFirebaseEmulator,
  );

  HouseholdRepository repository;
  AuthAccountService? authAccountService;
  var initialHouseholdId = '';
  var initialMemberUid = '';
  var initialMemberName = savedMemberName ?? '';
  var startOnWelcome = true;
  var isDemoMode = false;
  var firebaseReady = false;
  String? bootstrapError;

  if (_forceInMemoryRepo) {
    repository = InMemoryHouseholdRepository();
    authAccountService = InMemoryAuthAccountService();
    initialHouseholdId = HouseholdStatePolicy.defaultHouseholdId;
    initialMemberUid = _resolveDemoMemberUid(
      savedUid: savedMemberUid,
      savedName: savedMemberName,
    );
    initialMemberName = savedMemberName ?? 'Keni';
    startOnWelcome = false;
    isDemoMode = true;
  } else {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
      }

      if (_useFirebaseEmulator) {
        FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080);
        await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
      }

      authAccountService = FirebaseAuthAccountService(
        auth: FirebaseAuth.instance,
      );
      repository = FirestoreHouseholdRepository();
      firebaseReady = true;

      final currentUser = FirebaseAuth.instance.currentUser;
      final savedActiveHouseholdId = packSessionStore.getActiveHouseholdId();
      if (currentUser != null && savedActiveHouseholdId != null) {
        initialHouseholdId = savedActiveHouseholdId;
        initialMemberUid = currentUser.uid;
        startOnWelcome = false;
      }
    } on Object catch (e) {
      // Never silently drop into an in-memory repo pretending to cloud-sync.
      repository = InMemoryHouseholdRepository();
      bootstrapError = FeederViewModel.formatErrorMessage(e);
      startOnWelcome = true;
    }
  }

  final pushNotificationService = PushNotificationService(
    repository: repository,
    prefsStore: notificationPrefsStore,
    isSupportedPlatformOverride:
        firebaseReady && !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );
  final mealReminderService = MealReminderService(
    prefsStore: notificationPrefsStore,
    useEmulator: _useFirebaseEmulator,
  );

  var pushInitialized = false;
  late final FeederViewModel viewModel;

  void ensurePushInitialized(String householdId, String memberUid) {
    if (!firebaseReady || pushInitialized || viewModel.isDemoMode || viewModel.isWelcomeMode) {
      return;
    }
    pushInitialized = true;
    unawaited(
      pushNotificationService.initialize(
        householdId: householdId,
        memberUid: memberUid,
        onDeepLink: viewModel.handleIncomingUri,
      ),
    );
  }

  viewModel = FeederViewModel(
    repository: repository,
    widgetSyncService: widgetSyncService,
    scoopHolderStore: scoopHolderStore,
    packSessionStore: packSessionStore,
    authAccountService: authAccountService,
    pushNotificationService: pushNotificationService,
    notificationPrefsStore: notificationPrefsStore,
    mealReminderService: mealReminderService,
    onRealSessionActivated: ensurePushInitialized,
    initialHouseholdId: initialHouseholdId,
    initialMemberUid: initialMemberUid,
    initialMemberName: initialMemberName,
    startOnWelcome: startOnWelcome,
    isDemoMode: isDemoMode,
    bootstrapError: bootstrapError,
  );

  final bridgeLaunch = await widgetSyncService.initDeepLinkBridge(
    onDeepLinkReceived: viewModel.handleIncomingUri,
    onWidgetFeedRequested: viewModel.handleWidgetFeedAction,
  );

  runApp(
    WhoFedSnoopApp(
      viewModel: viewModel,
      themeModeController: themeModeController,
    ),
  );

  if (bridgeLaunch.initialWidgetFeedHouseholdId != null) {
    unawaited(
      viewModel.handleWidgetFeedAction(
        bridgeLaunch.initialWidgetFeedHouseholdId!,
      ),
    );
  }
  if (bridgeLaunch.initialUri != null) {
    unawaited(viewModel.handleIncomingUri(bridgeLaunch.initialUri!));
  }
  if (firebaseReady &&
      !startOnWelcome &&
      initialHouseholdId.isNotEmpty &&
      initialMemberUid.isNotEmpty) {
    ensurePushInitialized(initialHouseholdId, initialMemberUid);
  }
}

class WhoFedSnoopApp extends StatefulWidget {
  const WhoFedSnoopApp({
    super.key,
    required this.viewModel,
    this.themeModeController,
  });

  final FeederViewModel viewModel;
  final ThemeModeController? themeModeController;

  @override
  State<WhoFedSnoopApp> createState() => _WhoFedSnoopAppState();
}

class _WhoFedSnoopAppState extends State<WhoFedSnoopApp> with WidgetsBindingObserver {
  ThemeModeController? _ownedThemeController;

  ThemeModeController get _themeController =>
      widget.themeModeController ??
      (_ownedThemeController ??= ThemeModeController(InMemoryThemeModeStore()));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.viewModel.ensureWindowTransitionTimer();
  }

  @override
  void didUpdateWidget(covariant WhoFedSnoopApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.cancelWindowTransitionTimer();
      widget.viewModel.ensureWindowTransitionTimer();
    }
    if (oldWidget.themeModeController == null && widget.themeModeController != null) {
      _ownedThemeController?.dispose();
      _ownedThemeController = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.viewModel.cancelWindowTransitionTimer();
    _ownedThemeController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.viewModel.refreshForClockChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _themeController;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Who Fed Snoop?',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: controller.themeMode,
          builder: (context, child) => ThemeModeScope(
            notifier: controller,
            child: child ?? const SizedBox.shrink(),
          ),
          home: FeederView(viewModel: widget.viewModel),
        );
      },
    );
  }
}
