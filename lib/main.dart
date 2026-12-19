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
import 'data/services/meal_reminder_service.dart';
import 'data/services/notification_prefs_store.dart';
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

/// Pass `--dart-define=USE_IN_MEMORY_REPO=true` to force the offline in-memory repo.
const bool _forceInMemoryRepo = bool.fromEnvironment(
  'USE_IN_MEMORY_REPO',
  defaultValue: false,
);

String _resolveInitialInMemoryUid({
  required String? savedUid,
  required String? savedName,
}) {
  final trimmedUid = savedUid?.trim();
  if (trimmedUid != null && trimmedUid.isNotEmpty) {
    return trimmedUid;
  }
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
  try {
    final prefs = await SharedPreferences.getInstance();
    scoopHolderStore = SharedPreferencesScoopHolderStore(prefs);
    themeModeStore = SharedPreferencesThemeModeStore(prefs);
    notificationPrefsStore = SharedPreferencesNotificationPrefsStore(prefs);
  } on Object {
    scoopHolderStore = InMemoryScoopHolderStore();
    themeModeStore = InMemoryThemeModeStore();
    notificationPrefsStore = InMemoryNotificationPrefsStore();
  }

  final themeModeController = ThemeModeController(themeModeStore);
  final savedMemberName = scoopHolderStore.getMemberName();
  final savedMemberUid = scoopHolderStore.getMemberUid();

  final widgetSyncService = WidgetSyncService(
    useEmulator: _useFirebaseEmulator,
  );
  HouseholdRepository repository;
  var initialMemberUid = _resolveInitialInMemoryUid(
    savedUid: savedMemberUid,
    savedName: savedMemberName,
  );

  var firebaseReady = false;
  if (_forceInMemoryRepo) {
    repository = InMemoryHouseholdRepository();
  } else {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }

      if (_useFirebaseEmulator) {
        FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080);
        await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
      }

      final credential = await FirebaseAuth.instance.signInAnonymously();
      final uid = credential.user?.uid;
      if (uid != null) {
        initialMemberUid = uid;
      }

      final firestoreRepo = FirestoreHouseholdRepository();
      await firestoreRepo.ensureDefaultHousehold(
        memberUid: initialMemberUid,
        memberName: savedMemberName,
      );
      repository = firestoreRepo;
      firebaseReady = true;
    } on Object {
      // Fallback to in-memory repository if running offline or without Firebase platform support
      repository = InMemoryHouseholdRepository();
      initialMemberUid = _resolveInitialInMemoryUid(
        savedUid: savedMemberUid,
        savedName: savedMemberName,
      );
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

  final viewModel = FeederViewModel(
    repository: repository,
    widgetSyncService: widgetSyncService,
    scoopHolderStore: scoopHolderStore,
    pushNotificationService: pushNotificationService,
    mealReminderService: mealReminderService,
    initialMemberUid: initialMemberUid,
    initialMemberName: savedMemberName ?? 'Keni',
  );

  // Connect Android App Links / NFC / Home Screen Widget button & Web URL routing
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
      viewModel.handleWidgetFeedAction(bridgeLaunch.initialWidgetFeedHouseholdId!),
    );
  }
  if (bridgeLaunch.initialUri != null) {
    unawaited(viewModel.handleIncomingUri(bridgeLaunch.initialUri!));
  }
  unawaited(
    pushNotificationService.initialize(
      householdId: viewModel.household?.id ?? HouseholdStatePolicy.defaultHouseholdId,
      memberUid: initialMemberUid,
      onDeepLink: viewModel.handleIncomingUri,
    ),
  );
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
