import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/models/household.dart';
import '../../../../domain/models/meal_window.dart';
import '../../../../domain/models/treat_event.dart';
import '../../../core/app_theme.dart';
import '../../../core/snoop_art.dart';
import '../../../core/snoop_loading_scaffold.dart';
import '../../onboarding/views/onboarding_sheet.dart';
import '../../onboarding/views/scoop_holder_prompt_dialog.dart';
import '../../onboarding/views/welcome_pack_screen.dart';
import '../../settings/views/household_settings_sheet.dart';
import '../../treats/views/treat_jar_card.dart';
import '../view_models/feeder_view_model.dart';
import '../widgets/belly_log_history_section.dart';
import '../widgets/claim_nfc_tag_dialog.dart';
import '../widgets/feeder_banners.dart';
import '../widgets/hero_status_and_feed_card.dart';
import '../widgets/sitter_care_notes_banner.dart';

export '../widgets/belly_log_history_section.dart';
export '../widgets/feeder_banners.dart';
export '../widgets/hero_status_and_feed_card.dart';
export '../widgets/home_widget_preview_card.dart';
export '../widgets/today_meal_dots_strip.dart';

/// Main single-screen view designed around the "2-Second Rule":
/// 1. Glance immediately at Snoop's current meal window & daily treat jar state.
/// 2. Tap once to mark Snoop fed or log a treat and notify your partner.
class FeederView extends StatefulWidget {
  const FeederView({super.key, required this.viewModel});

  final FeederViewModel viewModel;

  static const Key heroFeedButtonKey = HeroStatusAndFeedCard.feedButtonKey;
  static const Key undoFeedButtonKey = UndoBar.undoButtonKey;
  static const Key toggleHistoryButtonKey = RecentHistorySection.toggleButtonKey;
  static const Key openScheduleButtonKey = HeroStatusAndFeedCard.openScheduleButtonKey;
  static const Key openPackHqButtonKey = Key('open_pack_hq_button');
  static const Key bonusMealButtonKey = HeroStatusAndFeedCard.bonusMealButtonKey;
  static const Key errorBannerKey = ErrorBanner.bannerKey;
  static const Key dismissErrorButtonKey = ErrorBanner.dismissButtonKey;
  static const Key retryHouseholdButtonKey = Key('retry_household_button');
  static const Key historyFilterAllKey = RecentHistorySection.filterAllKey;
  static const Key historyFilterMealsKey = RecentHistorySection.filterMealsKey;
  static const Key historyFilterTreatsKey = RecentHistorySection.filterTreatsKey;
  static const Key loadMoreHistoryButtonKey = RecentHistorySection.loadMoreButtonKey;
  static const Key demoModeBannerKey = ValueKey<String>('demo_mode_banner');
  static const Key startRealPackButtonKey = ValueKey<String>('demo_mode_start_real_pack_button');

  @override
  State<FeederView> createState() => _FeederViewState();
}

class _FeederViewState extends State<FeederView> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _undoBarKey = GlobalKey();
  bool _isScoopPromptOpen = false;
  bool _isClaimTagDialogOpen = false;
  bool _promptCheckScheduled = false;
  String? _lastSnackError;
  int _celebrationTick = 0;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_handleViewModelChanged);
    _schedulePromptCheck();
  }

  @override
  void didUpdateWidget(covariant FeederView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_handleViewModelChanged);
      widget.viewModel.addListener(_handleViewModelChanged);
      _lastSnackError = widget.viewModel.errorMessage;
      _schedulePromptCheck();
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_handleViewModelChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleViewModelChanged() {
    if ((widget.viewModel.needsScoopHolderPrompt && !_isScoopPromptOpen) ||
        (widget.viewModel.pendingUnclaimedTagToken != null && !_isClaimTagDialogOpen)) {
      _schedulePromptCheck();
    }
    final currentError = widget.viewModel.errorMessage;
    if (currentError == null) {
      _lastSnackError = null;
    } else if (currentError != _lastSnackError) {
      _lastSnackError = currentError;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
        if (!isCurrentRoute) return;
        _showActionSnackBar(
          '⚠️ $currentError',
          actionLabel: 'Dismiss',
          onAction: widget.viewModel.dismissError,
        );
      });
    }
  }

  void _showActionSnackBar(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final palette = context.snoopPalette;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: palette.collarGold,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }

  bool _isUndoBarOffscreen() {
    if (!_scrollController.hasClients) return false;
    if (_scrollController.offset > 120) return true;
    final undoContext = _undoBarKey.currentContext;
    if (undoContext == null) return false;
    final box = undoContext.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return top + box.size.height < kToolbarHeight;
  }

  Future<void> _handlePrimaryMealTap({bool isExtraMeal = false}) async {
    await widget.viewModel.markPetFed(isExtraMeal: isExtraMeal);
    if (!mounted) return;
    if (widget.viewModel.errorMessage == null && widget.viewModel.canUndo) {
      HapticFeedback.mediumImpact();
      setState(() => _celebrationTick++);
    }
  }

  Future<void> _handleQuickTreatTap(TreatPreset preset) async {
    final treat = await widget.viewModel.logQuickTreat(preset);
    if (treat != null && mounted) {
      HapticFeedback.lightImpact();
      setState(() => _celebrationTick++);
      if (_isUndoBarOffscreen()) {
        _showActionSnackBar(
          '${treat.emoji} ${treat.label} added — tap UNDO',
          actionLabel: 'UNDO',
          onAction: widget.viewModel.undoLastAction,
        );
      }
    }
  }

  Future<void> _handleDeleteTreat(String treatId) async {
    final vm = widget.viewModel;
    if (vm.isSitterMode) {
      TreatEvent? target;
      for (final treat in vm.todayTreats) {
        if (treat.id == treatId) {
          target = treat;
          break;
        }
      }
      if (target == null || !vm.canDeleteEntry(target.givenByUid, target.givenAt)) {
        _showActionSnackBar('Dog sitters can only delete their own treats within 10 minutes.');
        return;
      }
    }
    await vm.deleteTreat(treatId);
  }

  Future<void> _handleUndoTap() async {
    HapticFeedback.mediumImpact();
    await widget.viewModel.undoLastAction();
  }

  void _schedulePromptCheck() {
    if (_promptCheckScheduled) return;
    _promptCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _promptCheckScheduled = false;
      _maybeShowDialogs();
    });
  }

  Future<void> _maybeShowDialogs() async {
    await _maybeShowScoopHolderPrompt();
    await _maybeShowClaimTagDialog();
  }

  Future<void> _maybeShowScoopHolderPrompt() async {
    if (!mounted ||
        _isScoopPromptOpen ||
        widget.viewModel.isWelcomeMode ||
        widget.viewModel.isSitterMode ||
        widget.viewModel.isLoading ||
        widget.viewModel.household == null ||
        !widget.viewModel.needsScoopHolderPrompt) {
      return;
    }

    _isScoopPromptOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ScoopHolderPromptDialog(viewModel: widget.viewModel),
      );
    } finally {
      _isScoopPromptOpen = false;
    }
  }

  Future<void> _maybeShowClaimTagDialog() async {
    final token = widget.viewModel.pendingUnclaimedTagToken;
    if (!mounted ||
        _isClaimTagDialogOpen ||
        _isScoopPromptOpen ||
        token == null ||
        widget.viewModel.isLoading ||
        widget.viewModel.household == null ||
        widget.viewModel.needsScoopHolderPrompt) {
      return;
    }

    _isClaimTagDialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ClaimNfcTagDialog(
          viewModel: widget.viewModel,
          tagToken: token,
        ),
      );
    } finally {
      _isClaimTagDialogOpen = false;
    }
  }

  void _openHouseholdSettings(BuildContext context, Household household) {
    if (!widget.viewModel.canEditSettings) return;
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => HouseholdSettingsSheet(
        petName: household.petName,
        initialSchedule: widget.viewModel.schedule,
        initialDailyTreatLimit: widget.viewModel.dailyTreatLimit,
        todayLoggedWindowIds: widget.viewModel.todayLoggedWindowIds,
        showPetProfileSection: true,
        initialPetAvatar: household.petAvatar,
        initialPetSubtitle: household.petSubtitle,
        initialWeightLbs: household.weightLbs,
        initialCareNotes: household.careNotes,
        onSave: (schedule, dailyTreatLimit) => widget.viewModel.updateHouseholdSettings(
          schedule: schedule,
          dailyTreatLimit: dailyTreatLimit,
          rethrowOnError: true,
        ),
        onSaveWithProfile: ({
          required schedule,
          required dailyTreatLimit,
          required petName,
          required petAvatar,
          petSubtitle,
          weightLbs,
          careNotes,
        }) =>
            widget.viewModel.updateHouseholdSettings(
          schedule: schedule,
          dailyTreatLimit: dailyTreatLimit,
          petName: petName,
          petAvatar: petAvatar,
          petSubtitle: petSubtitle,
          clearPetSubtitle: petSubtitle == null || petSubtitle.trim().isEmpty,
          weightLbs: weightLbs,
          clearWeightLbs: weightLbs == null,
          careNotes: careNotes,
          clearCareNotes: careNotes == null || careNotes.trim().isEmpty,
          rethrowOnError: true,
        ),
      ),
    );
  }

  void _openPackHq(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OnboardingSheet(viewModel: widget.viewModel),
    );
  }

  static String? _previousCalendarDate(String yyyyMmDd) {
    final parts = yyyyMmDd.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return ActiveMealWindow.formatDate(DateTime(y, m, d - 1));
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (viewModel.isWelcomeMode && viewModel.household == null) {
          return WelcomePackScreen(viewModel: viewModel);
        }
        if (viewModel.isLoading) {
          return const SnoopLoadingScaffold();
        }

        final household = viewModel.household;
        if (household == null) {
          return FeederEmptyStateScaffold(
            errorMessage: viewModel.errorMessage,
            retryButtonKey: FeederView.retryHouseholdButtonKey,
            onDismissError: () {
              ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
              viewModel.dismissError();
            },
            onRetry: viewModel.retryHouseholdSubscription,
          );
        }

        final window = viewModel.activeWindow;
        final currentFeeding = viewModel.currentWindowFeeding;
        final isFed = currentFeeding != null;
        final isCompactHeight = MediaQuery.sizeOf(context).height < 680;
        final sectionGap = isCompactHeight ? 6.0 : 14.0;
        final windowYesterday = _previousCalendarDate(window.windowDate);
        final logicalDate = viewModel.currentLogicalDate;
        final logYesterday =
            logicalDate == window.windowDate ? windowYesterday : _previousCalendarDate(logicalDate);

        final bannerText = viewModel.partnerNotificationBanner;
        final recentNfcTap = bannerText != null &&
            (bannerText.contains('Snoop Tap Tag') || bannerText.contains('Tap-to-Feed'));
        final mood = SnoopMoodResolver.resolve(
          isFed: isFed,
          now: viewModel.currentNow,
          schedule: viewModel.schedule,
          recentNfcTap: recentNfcTap,
        );
        final quoteText = SnoopQuoteEngine.quoteFor(
          isFed: isFed,
          mood: mood,
          mealLabel: window.label,
          windowDate: window.windowDate,
          windowId: window.windowId,
          fedByName: currentFeeding?.fedByName,
          isExtraMeal: currentFeeding?.isExtraMeal ?? false,
          isChonkAlert: viewModel.isOverTreatLimit,
          petAvatar: household.petAvatar,
          isClassicSnoop: household.isClassicSnoopHousehold,
          petName: household.petName,
          weightLbs: household.weightLbs,
        );

        return Scaffold(
          appBar: buildFeederAppBar(
            context: context,
            petName: household.petName,
            joinCode: household.joinCode,
            isFed: isFed,
            petAvatar: household.petAvatar,
            subtitle: household.effectiveSubtitle,
            isSitterMode: viewModel.isSitterMode,
            isDemoMode: viewModel.isDemoMode,
            packHqButtonKey: FeederView.openPackHqButtonKey,
            onOpenPackHq: () => _openPackHq(context),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: <Widget>[
                    if (viewModel.isDemoMode)
                      _DemoModeBanner(
                        compact: isCompactHeight,
                        onStartRealPack: viewModel.exitDemoMode,
                      ),
                    FeederPinnedBanners(
                      errorMessage: viewModel.errorMessage,
                      partnerBanner: viewModel.partnerNotificationBanner,
                      isCompactHeight: isCompactHeight,
                      onDismissError: () {
                        ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
                        viewModel.dismissError();
                      },
                      onDismissPartnerBanner: viewModel.dismissPartnerBanner,
                    ),
                    Expanded(
                      child: ListView(
                        controller: _scrollController,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: isCompactHeight ? 4 : 12,
                        ),
                        children: <Widget>[
                          if (viewModel.isSitterMode &&
                              (household.careNotes?.trim().isNotEmpty ?? false)) ...<Widget>[
                            SitterCareNotesBanner(
                              petName: household.petName,
                              careNotes: household.careNotes!,
                              compact: isCompactHeight,
                            ),
                            SizedBox(height: sectionGap),
                          ],
                          HeroStatusAndFeedCard(
                            household: household,
                            window: window,
                            currentFeeding: currentFeeding,
                            isFed: isFed,
                            isLoggingMeal: viewModel.isLoggingMeal,
                            isCompactHeight: isCompactHeight,
                            activeMemberName: viewModel.currentMemberName,
                            yesterdayLogicalDate: windowYesterday,
                            mood: mood,
                            quoteText: quoteText,
                            celebrationTick: _celebrationTick,
                            canEditSettings: viewModel.canEditSettings,
                            onTapFeed: () => _handlePrimaryMealTap(),
                            onTapExtraMeal: () => _handlePrimaryMealTap(isExtraMeal: true),
                            onOpenSchedule: () => _openHouseholdSettings(context, household),
                          ),
                          if (viewModel.canUndo || viewModel.isUndoing) ...<Widget>[
                            SizedBox(height: sectionGap),
                            UndoBar(
                              key: _undoBarKey,
                              bannerText: viewModel.undoBannerText,
                              secondsRemaining: viewModel.undoSecondsRemaining,
                              isUndoing: viewModel.isUndoing,
                              onUndo: _handleUndoTap,
                            ),
                          ],
                          SizedBox(height: isCompactHeight ? 8 : 14),
                          TreatJarCard(
                            petName: household.petName,
                            todayTreats: viewModel.todayTreats,
                            dailyTreatLimit: viewModel.dailyTreatLimit,
                            currentMemberUid: viewModel.currentMemberUid,
                            isCompact: isCompactHeight,
                            activeLoggingPreset: viewModel.activeLoggingPreset,
                            deletingTreatIds: viewModel.deletingTreatIds,
                            onLogPreset: _handleQuickTreatTap,
                            onLogCustomTreat: ({
                              required label,
                              required quantity,
                              required caloriesPerUnit,
                              note,
                            }) async {
                              final treat = await viewModel.logCustomTreat(
                                label: label,
                                quantity: quantity,
                                caloriesPerUnit: caloriesPerUnit,
                                note: note,
                                rethrowOnError: true,
                              );
                              if (treat != null && mounted) {
                                HapticFeedback.lightImpact();
                                setState(() => _celebrationTick++);
                              }
                            },
                            onDeleteTreat: _handleDeleteTreat,
                            onOpenSettings: viewModel.canEditSettings
                                ? () => _openHouseholdSettings(context, household)
                                : null,
                          ),
                          SizedBox(height: isCompactHeight ? 10 : 16),
                          RecentHistorySection(
                            petName: household.petName,
                            isExpanded: viewModel.isHistoryExpanded,
                            isLoadingHistory: viewModel.isLoadingHistory,
                            isLoadingMore: viewModel.isLoadingMoreHistory,
                            canLoadMore: viewModel.canLoadMoreHistory,
                            onToggleExpanded: viewModel.toggleHistoryExpanded,
                            onLoadMore: viewModel.loadMoreHistory,
                            mealEvents: viewModel.history,
                            treatEvents: viewModel.recentTreats,
                            currentLogicalDate: logicalDate,
                            yesterdayLogicalDate: logYesterday,
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DemoModeBanner extends StatelessWidget {
  const _DemoModeBanner({required this.compact, required this.onStartRealPack});

  final bool compact;
  final VoidCallback onStartRealPack;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 4 : 6, 16, 0),
      child: Container(
        key: FeederView.demoModeBannerKey,
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 6 : 8),
        decoration: palette.comicCardDecoration(
          color: palette.hungrySurface,
          borderColor: palette.collarGold,
          borderRadius: 14,
          borderWidth: 1.8,
          shadowOffset: 2,
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.science_outlined, size: 16, color: palette.inkPrimary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Demo Mode — logs stay on this device',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: palette.inkPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: FeederView.startRealPackButtonKey,
              onPressed: onStartRealPack,
              style: TextButton.styleFrom(
                backgroundColor: palette.collarGold,
                foregroundColor: palette.onCollarGold,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: const Size(64, 44),
                tapTargetSize: MaterialTapTargetSize.padded,
                side: BorderSide(color: palette.strongBorderColor, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(
                'Start Real Pack',
                style: AppTheme.displayStyle(fontSize: 11.5, color: palette.onCollarGold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
