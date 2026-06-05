// [Comment] Core Dart libraries for handling streams (continuous data flow) and basic math operations.
import 'dart:async';
import 'dart:math';

// [Comment] A utility package that makes working with lists easier (e.g., finding the last item in a list).
import 'package:collection/collection.dart';
// [Comment] Importing the core data models used across this enterprise app.
import 'package:digit_data_model/data_model.dart';
// [Comment] Importing the app's custom, standardized UI design system (buttons, cards, themes).
import 'package:digit_ui_components/digit_components.dart';
import 'package:digit_ui_components/theme/digit_extended_theme.dart';
import 'package:digit_ui_components/utils/component_utils.dart';
import 'package:digit_ui_components/utils/date_utils.dart';
import 'package:digit_ui_components/widgets/atoms/pop_up_card.dart';
import 'package:digit_ui_components/widgets/molecules/digit_card.dart';
import 'package:digit_ui_components/widgets/molecules/show_pop_up.dart';
// [Comment] Standard Flutter framework for building user interfaces.
import 'package:flutter/material.dart';
// [Comment] The state management library used to separate UI from business logic.
import 'package:flutter_bloc/flutter_bloc.dart';
// [Comment] A library for building complex, data-driven forms easily.
import 'package:reactive_forms/reactive_forms.dart';
// [Comment] Background service to handle uploading/downloading data while the user works.
import 'package:sync_service/blocs/sync/sync.dart';

// [Comment] Internal app imports to access specific logic (BLoCs) for downloading beneficiaries, managing routing, and translating text.
import '../blocs/app_initialization/app_initialization.dart';
import '../blocs/hf_referral_downsync/hf_referral_downsync.dart';
import '../blocs/localization/localization.dart';
import '../blocs/projects_beneficiary_downsync/project_beneficiaries_downsync.dart';
import '../data/local_store/app_shared_preferences.dart';
import '../data/local_store/no_sql/schema/app_configuration.dart';
import '../models/entities/roles_type.dart';
import '../router/app_router.dart';
import '../utils/environment_config.dart';
import '../utils/i18_key_constants.dart' as i18;
import '../utils/utils.dart';
import '../widgets/localized.dart';

// [Comment] This annotation tells the app's routing system that this class represents a full, navigable screen.
@RoutePage()
/// ============================================================
/// BoundarySelectionPage
/// ============================================================
/// This page allows users to select geographic boundaries
/// for the health campaign project
/// 
/// BOUNDARY HIERARCHY CONCEPT:
/// Boundaries form a hierarchical tree structure:
/// - Level 0: State/Province (e.g., "Kwara")
/// - Level 1: District/Zone (e.g., "Ilorin")
/// - Level 2: Local Council (e.g., "Ilorin East")
/// - Level 3: Ward (smallest administrative unit)
/// 
/// USER ROLE-BASED BEHAVIOR:
/// - DISTRIBUTOR: Required to select boundaries (one or more)
/// - HEALTH FACILITY WORKER: Can optionally select boundaries
/// - System uses selected boundaries to filter beneficiaries for download
/// 
/// WORKFLOW:
/// 1. Page loads and initializes BLOCs and sync services
/// 2. Form is built dynamically based on boundary hierarchy
/// 3. User selects boundaries level by level
/// 4. When user clicks Submit → Download beneficiary data for selected boundaries
/// 5. Show download progress dialog
/// 6. On success → Navigate to Team Selection or Home
/// ============================================================
// [Comment] A Stateful widget that automatically inherits logic for displaying translated text (LocalizedStatefulWidget).
class BoundarySelectionPage extends LocalizedStatefulWidget {
  const BoundarySelectionPage({
    super.key,
    super.appLocalizations,
  });

  @override
  State<BoundarySelectionPage> createState() => _BoundarySelectionPageState();
}

class _BoundarySelectionPageState
    extends LocalizedState<BoundarySelectionPage> {
  // ============================================================
  // STATE VARIABLES
  // ============================================================
  
  /// Controls whether user can pop (exit) this page
  // [Comment] Used to lock the screen so the user can't hit the "back" button while data is actively downloading.
  bool shouldPop = false;
  
  /// Stores form controls for each boundary level
  /// Example: {'district': FormControl(), 'block': FormControl()}
  // [Comment] A dictionary keeping track of what the user has selected in every dropdown menu on the screen.
  Map<String, AbstractControl<dynamic>> formControls = {};
  
  /// Counter variable (not actively used in current logic)
  int i = 0;
  
  /// Tracks count of pending sync operations
  // [Comment] Keeps track of how many records the device needs to upload to the main server.
  int pendingSyncCount = 0;
  
  /// ValueNotifier to track if user clicked submit button
  /// Used to disable/enable submit button and prevent double-clicking
  // [Comment] ValueNotifier automatically updates the UI instantly when its value changes. Great for disabling buttons immediately.
  final clickedStatus = ValueNotifier<bool>(false);
  
  /// Stream to broadcast download progress to download dialog
  // [Comment] A "pipe" that pushes progress percentages (e.g., 20%, 60%) to a loading popup dialog.
  StreamController<DownloadProgressData> downloadProgress =
      StreamController<DownloadProgressData>.broadcast();
  
  /// Map of TextEditingControllers for dropdown fields
  /// Used to display selected values in dropdown
  Map<String, TextEditingController> dropdownControllers = {};
  
  /// Subscription to listen for sync count changes
  // [Comment] A persistent connection to the background sync service.
  late StreamSubscription syncSubscription;
  
  /// Stores the least level boundaries (lowest administrative division)
  /// These are used when user selects the deepest level
  // [Comment] Caches the absolute lowest level (like Villages/Wards) so they can be processed quickly.
  var leastLevelBoundaries;
  
  /// Locale setting for translations (e.g., "en_NG" for English Nigeria)
  // [Comment] Hardcoded default language setting for this specific implementation.
  final String setLocale = "en_NG";

  // [Comment] This function fires exactly once when the screen is first opened. It's the setup phase.
  @override
  void initState() {
    // Step 1: Trigger sync refresh to check for new data
    // [Comment] Pings the background engine: "Wake up and check if we need to send/receive data."
    context.syncRefresh();
    
    // Step 2: Set up localization for common labels
    // [Comment] Pre-loads the translated text for specific buttons so they don't pop in late.
    LocalizationParams().setModule('common', false);
    LocalizationParams().setCode([
      i18.common.coreCommonContinue,
      i18.common.coreCommonSubmit,
      i18.common.maxBoundarySelectionReached
    ]);
    
    // Step 3: Trigger sync service to sync any pending data
    // [Comment] Tell the SyncBloc to start pushing any offline work to the server right now.
    context.read<SyncBloc>().add(SyncRefreshEvent(context.loggedInUserUuid));
    
    // Step 4: Reset Beneficiary DownSync state (no pending downloads)
    // [Comment] Cleans the slate. If a previous download crashed or finished, we want to start fresh here.
    context.read<BeneficiaryDownSyncBloc>().add(
          const DownSyncResetStateEvent(),
        );
    
    // Step 5: Reset HF Referral DownSync state (no pending downloads)
    // [Comment] Clears any lingering states related to Health Facility downloads.
    context.read<HFReferralDownSyncBloc>().add(
          const HFReferralDownSyncResetStateEvent(),
        );
    
    super.initState();
    
    // Step 6: Start listening to sync count changes
    // [Comment] Boot up the listener so the UI knows exactly how many items are waiting to upload.
    listenToSyncCount();
  }

  // [Comment] Fires when the user navigates away from the screen, but it hasn't been completely destroyed yet.
  @override
  void deactivate() {
    // When page loses focus, reset download states
    // [Comment] Safety check to ensure we aren't leaving messy states behind if they switch tabs or screens.
    context.read<BeneficiaryDownSyncBloc>().add(
          const DownSyncResetStateEvent(),
        );
    context.read<HFReferralDownSyncBloc>().add(
          const HFReferralDownSyncResetStateEvent(),
        );
    super.deactivate();
  }

  // [Comment] Fires when the screen is permanently closed and removed from memory.
  @override
  void dispose() {
    // Step 1: Mark as clicked (prevent further interactions)
    clickedStatus.value = true;
    // Step 2: Dispose the ValueNotifier
    // [Comment] Releases the memory holding this variable. Crucial to prevent app crashes from memory leaks.
    clickedStatus.dispose();
    // Step 3: Cancel sync subscription
    // [Comment] Closes the active connection to the background sync. Saves battery and CPU.
    syncSubscription.cancel();
    // Step 4: Close download progress stream
    // [Comment] Closes the data pipe feeding the progress bar.
    downloadProgress.close();
    super.dispose();
  }

  // [Comment] The core function that paints the actual UI on the screen.
  @override
  Widget build(BuildContext context) {
    // ============================================================
    // DETERMINE USER ROLE
    // ============================================================
    
    /// Check if user has DISTRIBUTOR role
    /// Distributors handle stock distribution and must select boundaries
    // [Comment] Reads the user's profile to see if they are a mobile field worker (Distributor).
    bool isDistributor = context.loggedInUserRoles
        .where(
          (role) => role.code == RolesType.distributor.toValue(),
        )
        .toList()
        .isNotEmpty;

    /// Check if user has HEALTH FACILITY WORKER role
    /// Health facility workers work at specific facilities
    // [Comment] Reads the profile to see if they are a stationary worker at a clinic.
    bool isHealthFacilityWorker = context.loggedInUserRoles
        .where(
          (role) => role.code == RolesType.healthFacilityWorker.toValue(),
        )
        .toList()
        .isNotEmpty;

    /// Check if user is ONLY a Health Facility Worker (no other roles)
    // [Comment] This distinction is made because Distributors and Facility Workers have totally different rules for picking maps/boundaries later on.
    bool isHealthFacilityWorkerOnly = isHealthFacilityWorker && !isDistributor;
    /// ============================================================
    /// MAIN BUILD LOGIC
    /// ============================================================
    // [Comment] Wraps the entire screen to intercept the device's physical or gesture "Back" button.
    return PopScope(
      canPop: shouldPop,
      // [Comment] Listens to the global App Initialization state to ensure configurations (like languages) are loaded before rendering.
      child: BlocBuilder<AppInitializationBloc, AppInitializationState>(
          builder: (context, initState) {
        // [Comment] Listens to the Boundary state to render the dropdown menus based on what locations are available.
        return BlocBuilder<BoundaryBloc, BoundaryState>(
          builder: (context, state) {
            /// Get the last selected boundary from the map
            // [Comment] Finds the deepest geographic level the user has currently picked (e.g., if they picked State and District, this returns District).
            final selectedBoundary = state.selectedBoundaryMap.entries
                .lastWhereOrNull((element) => element.value != null);
            return Scaffold(
              body: Builder(
                builder: (context) {
                  /// Show loading indicator while boundaries are being fetched
                  // [Comment] If the app is still fetching the list of districts/wards from the local DB, show a spinner.
                  if (state.loading) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  /// Extract boundary level names (e.g., ['district', 'block', 'ward'])
                  // [Comment] Creates a list of the levels defined for this specific project.
                  final labelList = state.selectedBoundaryMap.keys.toList();

                  // [Comment] Ensures the UI only builds if the 'AppInitializationBloc' is in the 'initialized' state.
                  return initState.maybeWhen(
                    orElse: () => const Offstage(),
                    initialized: (appConfiguration, _, __) =>
                        // [Comment] A listener that specifically watches for changes in the Boundary data (like when new boundaries are loaded).
                        BlocListener<BoundaryBloc, BoundaryState>(
                      listener: (context, state) {
                        // [Comment] If we successfully loaded a list of boundaries...
                        if (state.boundaryList.isNotEmpty) {
                          // [Comment] Extract the raw codes of those boundaries (e.g., "KWARA_STATE", "ILORIN_EAST").
                          final finalCodes =
                              state.boundaryList.map((e) => e.code!).toList();

                          // [Comment] Extract the level labels (e.g., "ADMIN_LEVEL_1_DISTRICT").
                          final labelCodeList = state.selectedBoundaryMap.keys
                              .map((key) =>
                                  '${envConfig.variables.hierarchyType}_$key')
                              .toList();

                          // [Comment] Combine boundary codes, level labels, and common button text into one giant list.
                          final combinedCodes = [
                            ...finalCodes,
                            ...labelCodeList,
                            i18.common.coreCommonSubmit,
                            i18.common.maxBoundarySelectionReached
                          ];

                          // [Comment] Push this list to the Localization engine so the app knows to translate these specific words immediately.
                          LocalizationParams().setCode(combinedCodes);
                          context.read<LocalizationBloc>().add(
                              LocalizationEvent.onUpdateLocalizationIndex(
                                  index: appConfiguration.languages!.indexWhere(
                                      (element) =>
                                          element.value ==
                                          AppSharedPreferences()
                                              .getSelectedLocale),
                                  code: setLocale));
                        }
                      },
                      // [Comment] The ReactiveFormBuilder links the UI dropdowns to the logical form controls created in the 'buildForm' method.
                      child: ReactiveFormBuilder(
                        form: () => buildForm(state, appConfiguration),
                        builder: (context, form, child) => ScrollableContent(
                            // [Comment] The footer contains the "Submit" button and the massive listener for the Download process.
                            footer: BlocListener<BeneficiaryDownSyncBloc,
                                BeneficiaryDownSyncState>(
                              listener: (context, downSyncState) {
                                // [Comment] Ensure boundary translations are active before showing download popups.
                                LocalizationParams()
                                    .setModule('boundary', true);
                                context.read<LocalizationBloc>().add(
                                    LocalizationEvent.onUpdateLocalizationIndex(
                                        index: appConfiguration.languages!
                                            .indexWhere((element) =>
                                                element.value ==
                                                AppSharedPreferences()
                                                    .getSelectedLocale),
                                        code: setLocale));
                                        
                                // [Comment] A tiny delay to ensure the UI thread is free before triggering heavy popups.
                                Future.delayed(const Duration(milliseconds: 10),
                                    () {
                                  // [Comment] This 'maybeWhen' maps every possible stage of the downloading process to a specific UI Dialog.
                                  downSyncState.maybeWhen(
                                    orElse: () => false,
                                    
                                    // [Comment] State: Preparing to download. Shows a basic "In Progress" spinner dialog.
                                    loading: (isPop) => {
                                      if (isPop)
                                        {
                                          Navigator.of(
                                            context,
                                            rootNavigator: true,
                                          ).popUntil(
                                            (route) => route is! PopupRoute,
                                          ),
                                        },
                                      DigitSyncDialog.show(
                                        context,
                                        type: DialogType.inProgress,
                                        label: localizations.translate(
                                          i18.beneficiaryDetails
                                              .dataDownloadInProgress,
                                        ),
                                        barrierDismissible: false,
                                      ),
                                    },
                                    
                                    // [Comment] State: Calculations done, ready to trigger the actual data fetching event.
                                    getBatchSize: (
                                      batchSize,
                                      projectId,
                                      boundaries,
                                      pendingSyncCount,
                                    ) =>
                                        context
                                            .read<BeneficiaryDownSyncBloc>()
                                            .add(
                                              DownSyncAllBoundariesEvent(
                                                projectId: context.projectId,
                                                boundaries: boundaries,
                                                batchSize: batchSize,
                                                pendingSyncCount:
                                                    pendingSyncCount,
                                              ),
                                            ),
                                            
                                    // [Comment] State: User has unsynced offline work. Shows a dialog forcing them to upload their work before they can download new data.
                                    pendingSync: () => showDownloadDialog(
                                      context,
                                      model: DownloadBeneficiary(
                                        title: localizations.translate(
                                          i18.syncDialog.pendingSyncLabel,
                                        ),
                                        projectId: context.projectId,
                                        appConfiguartion: appConfiguration,
                                        boundaries:
                                            state.selectedLastLevelBoundaries,
                                        content: localizations.translate(
                                          i18.syncDialog.pendingSyncContent,
                                        ),
                                        primaryButtonLabel:
                                            localizations.translate(
                                          i18.acknowledgementSuccess.goToHome,
                                        ),
                                      ),
                                      dialogType:
                                          DigitProgressDialogType.pendingSync,
                                      isPop: true,
                                    ),
                                    
                                    // [Comment] State: Server responded with how many records exist for the selected boundary. Asks user to confirm the download.
                                    dataFound: (initialServerCount, batchSize,
                                        boundaryCounts) {
                                      clickedStatus.value = false; // [Comment] Re-enable the submit button in case they cancel.
                                      showDownloadDialog(
                                        context,
                                        model: DownloadBeneficiary(
                                          title: localizations.translate(
                                            initialServerCount > 0
                                                ? i18.beneficiaryDetails
                                                    .dataFound
                                                : i18.beneficiaryDetails
                                                    .noDataFound,
                                          ),
                                          appConfiguartion: appConfiguration,
                                          projectId: context.projectId,
                                          boundaries:
                                              state.selectedLastLevelBoundaries,
                                          batchSize: batchSize,
                                          totalCount: initialServerCount,
                                          boundaryCounts: boundaryCounts,
                                          content: localizations.translate(
                                            initialServerCount > 0
                                                ? i18.beneficiaryDetails
                                                    .dataFoundContent
                                                : i18.beneficiaryDetails
                                                    .noDataFoundContent,
                                          ),
                                          primaryButtonLabel:
                                              localizations.translate(
                                            initialServerCount > 0
                                                ? i18.common.coreCommonDownload
                                                : i18.common.coreCommonGoback,
                                          ),
                                          // [Comment] Provide an option to skip downloading if they just want to work with what they already have offline.
                                          secondaryButtonLabel:
                                              localizations.translate(
                                            initialServerCount > 0
                                                ? i18.beneficiaryDetails
                                                    .proceedWithoutDownloading
                                                : i18.acknowledgementSuccess
                                                    .goToHome,
                                          ),
                                        ),
                                        dialogType:
                                            DigitProgressDialogType.dataFound,
                                        isPop: true,
                                        onProceedWithoutDownloading: isDistributor
                                            ? () => context.router.replaceAll(
                                                [SelectTeamMembersRoute()])
                                            : null,
                                      );
                                    },
                                    
                                    // [Comment] State: Actively downloading. Calculates the percentage (synced / total) and pushes it to the UI stream.
                                    inProgress: (syncCount, totalCount) {
                                      final progressData = DownloadProgressData(
                                        // [Comment] Math.min ensures the progress bar never exceeds 1.0 (100%), even if there's a counting glitch.
                                        progress: min(
                                          (syncCount) / (totalCount),
                                          1,
                                        ),
                                        boundaryName: localizations.translate(
                                          state.selectedLastLevelBoundaries
                                                  .firstOrNull?.code ??
                                              '',
                                        ),
                                        syncedCount: syncCount,
                                        totalCount: totalCount,
                                        currentIndex: 0,
                                        totalBoundaries: 1,
                                      );
                                      // [Comment] If the download has literally just started (0 records synced so far), open the progress dialog UI.
                                      if (syncCount < 1) {
                                        showDownloadDialog(
                                          context,
                                          model: DownloadBeneficiary(
                                            title: localizations.translate(
                                              i18.beneficiaryDetails
                                                  .dataDownloadInProgress,
                                            ),
                                            projectId: context.projectId,
                                            boundaries: state
                                                .selectedLastLevelBoundaries,
                                            appConfiguartion: appConfiguration,
                                            syncCount: syncCount,
                                            totalCount: totalCount,
                                          ),
                                          dialogType: DigitProgressDialogType
                                              .inProgress,
                                          isPop: true,
                                          downloadProgressController:
                                              downloadProgress,
                                          initialProgressData: progressData,
                                        );
                                      }
                                      // [Comment] Push the newly calculated percentage (e.g., 50%) into the data stream so the progress bar animates forward.
                                      downloadProgress.add(progressData);
                                    },
                                    
                                    // [Comment] State: The download finished completely and successfully.
                                    success: (result) {
                                      // [Comment] Get the exact timestamp of when the sync completed.
                                      int? epochTime = result.lastSyncedTime;

                                      // [Comment] Convert the raw computer timestamp into a human-readable date and time.
                                      String date =
                                          '${DigitDateUtils.getTimeFromTimestamp(epochTime!)} on ${DigitDateUtils.getDateFromTimestamp(epochTime)}';
                                          
                                      // [Comment] Build a highly detailed, translated summary receipt. It includes the location name, status, time, and how many records were saved.
                                      String dataDescription =
                                          "${localizations.translate(
                                        i18.beneficiaryDetails.downloadreport,
                                      )}\n\n\n${localizations.translate(
                                        i18.beneficiaryDetails.boundary,
                                      )} ${localizations.translate(result.locality!)}\n${localizations.translate(
                                        i18.beneficiaryDetails.status,
                                      )} ${localizations.translate(
                                        i18.beneficiaryDetails
                                            .downloadcompleted,
                                      )}\n${localizations.translate(
                                        i18.beneficiaryDetails.downloadedon,
                                      )} $date\n${localizations.translate(
                                        i18.beneficiaryDetails.recordsdownload,
                                      )} ${result.totalCount}/${result.totalCount}";
                                      
                                      // [Comment] Forcefully close any open loading dialogs or popups so we have a clean screen to navigate from.
                                      Navigator.of(
                                        context,
                                        rootNavigator: true,
                                      ).popUntil(
                                        (route) => route is! PopupRoute,
                                      );
                                      
                                      // [Comment] Navigate the user away from the Boundary Selection page and onto the "Acknowledgement" (Success) screen.
                                      context.router
                                          .popAndPush((AcknowledgementRoute(
                                        isDataRecordSuccess: true,
                                        // [Comment] If they are a Distributor, the success screen gives them a button to go select their team next.
                                        showSelectTeam: isDistributor,
                                        description: dataDescription,
                                        label: localizations.translate(i18
                                            .acknowledgementSuccess
                                            .dataDownloadedSuccessLabel),
                                        // [Comment] Pass all the formatted data so the Success screen can render it neatly in a table.
                                        descriptionTableData: {
                                          localizations.translate(
                                            i18.beneficiaryDetails.boundary,
                                          ): localizations
                                              .translate(result.locality!),
                                          localizations.translate(
                                            i18.beneficiaryDetails.status,
                                          ): localizations.translate(
                                            i18.beneficiaryDetails
                                                .downloadcompleted,
                                          ),
                                          localizations.translate(
                                            i18.beneficiaryDetails.downloadtime,
                                          ): date,
                                          localizations.translate(
                                            i18.beneficiaryDetails
                                                .totalrecorddownload,
                                          ): '${result.totalCount}/${result.totalCount}',
                                        },
                                      )));
                                    },
                                    
                                    // [Comment] State: The download crashed midway through (e.g., internet dropped).
                                    failed: () => showDownloadDialog(
                                      context,
                                      model: DownloadBeneficiary(
                                        title: localizations.translate(
                                          i18.common.coreCommonDownloadFailed,
                                        ),
                                        appConfiguartion: appConfiguration,
                                        projectId: context.projectId,
                                        pendingSyncCount: pendingSyncCount,
                                        boundaries:
                                            state.selectedLastLevelBoundaries,
                                        content: localizations.translate(
                                          i18.beneficiaryDetails
                                              .dataFoundContent,
                                        ),
                                        // [Comment] Give them a button to try downloading again.
                                        primaryButtonLabel:
                                            localizations.translate(
                                          i18.syncDialog.retryButtonLabel,
                                        ),
                                        // [Comment] Give them a fallback button to just proceed with whatever data they already managed to get.
                                        secondaryButtonLabel:
                                            localizations.translate(
                                          i18.beneficiaryDetails
                                              .proceedWithoutDownloading,
                                        ),
                                      ),
                                      dialogType:
                                          DigitProgressDialogType.failed,
                                      isPop: true,
                                      onProceedWithoutDownloading: isDistributor
                                          ? () => context.router.replaceAll(
                                              [SelectTeamMembersRoute()])
                                          : null,
                                    ),
                                    
                                    // [Comment] State: The app couldn't even connect to the server initially to ask how many records exist.
                                    totalCountCheckFailed: () =>
                                        showDownloadDialog(
                                      context,
                                      model: DownloadBeneficiary(
                                        title: localizations.translate(
                                          i18.beneficiaryDetails
                                              .unableToCheckDataInServer,
                                        ),
                                        appConfiguartion: appConfiguration,
                                        projectId: context.projectId,
                                        pendingSyncCount: pendingSyncCount,
                                        boundaries:
                                            state.selectedLastLevelBoundaries,
                                        primaryButtonLabel:
                                            localizations.translate(
                                          i18.syncDialog.retryButtonLabel,
                                        ),
                                        secondaryButtonLabel:
                                            localizations.translate(
                                          i18.beneficiaryDetails
                                              .proceedWithoutDownloading,
                                        ),
                                      ),
                                      dialogType:
                                          DigitProgressDialogType.checkFailed,
                                      isPop: true,
                                      onProceedWithoutDownloading: isDistributor
                                          ? () => context.router.replaceAll(
                                              [SelectTeamMembersRoute()])
                                          : null,
                                    ),
                                    
                                    // [Comment] State: The phone's hard drive is full. The database rejected the save operation.
                                    insufficientStorage: () {
                                      clickedStatus.value = false; // [Comment] Re-enable the submit button.
                                      showDownloadDialog(
                                        context,
                                        model: DownloadBeneficiary(
                                          title: localizations.translate(
                                            i18.beneficiaryDetails
                                                .insufficientStorage,
                                          ),
                                          content: localizations.translate(i18
                                              .beneficiaryDetails
                                              .insufficientStorageContent),
                                          projectId: context.projectId,
                                          appConfiguartion: appConfiguration,
                                          boundaries:
                                              state.selectedLastLevelBoundaries,
                                          // [Comment] Provide an 'Ok' button so the user can acknowledge they need to clear space on their device.
                                          primaryButtonLabel:
                                              localizations.translate(
                                            i18.common.coreCommonOk,
                                          ),
                                        ),
                                        dialogType: DigitProgressDialogType
                                            .insufficientStorage,
                                        isPop: true,
                                      );
                                    },
                                    
                                    // [Comment] State: Actively downloading data for MULTIPLE selected villages/wards at the same time.
                                    multiBoundaryInProgress: (
                                      currentIndex, // [Comment] Which boundary are we currently downloading (e.g., boundary 2 out of 5).
                                      totalBoundaries, // [Comment] How many total boundaries the user selected.
                                      boundaryName,
                                      syncCount,
                                      totalCount,
                                    ) {
                                      // [Comment] Construct the progress data just like single-boundary, but pass the multi-boundary variables so the UI can show "Downloading Ward A (1 of 3)".
                                      final progressData = DownloadProgressData(
                                        progress: min(
                                          (syncCount) /
                                              (totalCount == 0
                                                  ? 1
                                                  : totalCount), // [Comment] Protect against divide-by-zero errors.
                                          1,
                                        ),
                                        boundaryName: localizations.translate(
                                          boundaryName,
                                        ),
                                        syncedCount: syncCount,
                                        totalCount: totalCount,
                                        currentIndex: currentIndex,
                                        totalBoundaries: totalBoundaries,
                                      );
                                      // [Comment] If we are at the very start of the very first boundary download, open the progress popup on screen.
                                      if (syncCount < 1 && currentIndex == 0) {
                                        showDownloadDialog(
                                          context,
                                          model: DownloadBeneficiary(
                                            title: localizations.translate(
                                              i18.beneficiaryDetails
                                                  .dataDownloadInProgress,
                                            ),
                                            projectId: context.projectId,
                                            boundaries: state
                                                .selectedLastLevelBoundaries,
                                            appConfiguartion: appConfiguration,
                                            syncCount: syncCount,
                                            totalCount: totalCount,
                                          ),
                                          dialogType: DigitProgressDialogType
                                              .inProgress,
                                          isPop: true,
                                          downloadProgressController:
                                              downloadProgress,
                                          initialProgressData: progressData,
                                        );
                                      }
                                      // [Comment] Push the progress data into the stream so the UI progress bar moves.
                                      downloadProgress.add(progressData);
                                    },
                                    
                                    // [Comment] State: The app successfully finished downloading data for MULTIPLE selected boundaries.
                                    multiBoundarySuccess: (results) {
                                      // [Comment] Grab the exact current timestamp for the success receipt.
                                      final now =
                                          DateTime.now().millisecondsSinceEpoch;
                                      String date =
                                          '${DigitDateUtils.getTimeFromTimestamp(now)} on ${DigitDateUtils.getDateFromTimestamp(now)}';
                                          
                                      // [Comment] Use 'fold' to mathematically sum up all the records downloaded across every single boundary.
                                      int totalRecords = results.fold(
                                          0,
                                          (sum, r) =>
                                              sum + (r.totalCount ?? 0));
                                              
                                      // [Comment] Extract the names of all the boundaries downloaded and join them with commas (e.g., "Ward A, Ward B, Ward C").
                                      String boundaryNames = results
                                          .map((r) => localizations
                                              .translate(r.locality ?? ''))
                                          .join(', ');
                                          
                                      // [Comment] Forcefully close the loading popups.
                                      Navigator.of(
                                        context,
                                        rootNavigator: true,
                                      ).popUntil(
                                        (route) => route is! PopupRoute,
                                      );
                                      
                                      // [Comment] Navigate to the Acknowledgement (Success) screen, passing in all the calculated multi-boundary stats.
                                      context.router
                                          .popAndPush((AcknowledgementRoute(
                                        isDataRecordSuccess: true,
                                        showSelectTeam: isDistributor,
                                        description: '',
                                        label: localizations.translate(i18
                                            .acknowledgementSuccess
                                            .dataDownloadedSuccessLabel),
                                        descriptionTableData: {
                                          localizations.translate(
                                            i18.beneficiaryDetails.boundary,
                                          ): boundaryNames,
                                          localizations.translate(
                                            i18.beneficiaryDetails.status,
                                          ): localizations.translate(
                                            i18.beneficiaryDetails
                                                .downloadcompleted,
                                          ),
                                          localizations.translate(
                                            i18.beneficiaryDetails.downloadtime,
                                          ): date,
                                          localizations.translate(
                                            i18.beneficiaryDetails
                                                .totalrecorddownload,
                                          ): '$totalRecords/$totalRecords',
                                        },
                                      )));
                                    },
                                  );
                                });
                              },
                              
                              // [Comment] This 'child' is the main content area rendered below the dropdowns. It contains the Submit button.
                              child: DigitCard(
                                  margin: const EdgeInsets.only(top: spacer2),
                                  children: [
                                    SafeArea(
                                      // [Comment] Listens to 'clickedStatus'. If the user clicks Submit, this instantly updates the UI so they can't double-click it.
                                      child: ValueListenableBuilder(
                                        valueListenable: clickedStatus,
                                        builder: (context, bool isClicked, _) {
                                          return DigitButton(
                                            mainAxisSize: MainAxisSize.max,
                                            // [Comment] Disable the button IF: nothing is selected yet, OR the user already clicked it.
                                            isDisabled: (selectedBoundary ==
                                                        null &&
                                                    state
                                                        .selectedLastLevelBoundaries
                                                        .isEmpty) ||
                                                isClicked,
                                            label: localizations.translate(
                                              i18.common.coreCommonSubmit,
                                            ),
                                            type: DigitButtonType.primary,
                                            size: DigitButtonSize.large,
                                            
                                            // [Comment] The core logic that runs when the user taps "Submit".
                                            onPressed: () async {
                                              // [Comment] Step 1: Validation. Check if the reactive form is valid, AND run our custom role-based validation.
                                              if (!form.valid ||
                                                  validateAllBoundarySelection(
                                                    isDistributor:
                                                        isDistributor,
                                                    isHealthFacilityWorker:
                                                        isHealthFacilityWorker,
                                                  )) {
                                                // [Comment] If validation fails, unlock the button so they can try again.
                                                clickedStatus.value = false;
                                                // [Comment] Show a red error toast telling them to fill in the required fields.
                                                Toast.showToast(
                                                  context,
                                                  message: localizations
                                                      .translate(i18.common
                                                          .corecommonRequired),
                                                  type: ToastType.error,
                                                  position: ToastPosition
                                                      .aboveOneButtonFooter,
                                                );
                                              } else {
                                                // [Comment] Step 2: Validation passed. Lock the screen so they can't swipe back during processing.
                                                setState(() {
                                                  shouldPop = true;
                                                });

                                                // [Comment] Save the chosen boundaries into the BLoC state so the rest of the app can use them.
                                                context
                                                    .read<BoundaryBloc>()
                                                    .add(
                                                      const BoundarySubmitEvent(),
                                                    );
                                                
                                                // [Comment] Check if we actually have internet to download data.
                                                bool isOnline =
                                                    await getIsConnected();

                                                if (context.mounted) {
                                                  // [Comment] ROUTING BRANCH 1: User is a Distributor AND has internet.
                                                  if (isOnline &&
                                                      isDistributor) {
                                                    // [Comment] Trigger the event to download Household/Beneficiary data for the areas they just selected.
                                                    context
                                                        .read<
                                                            BeneficiaryDownSyncBloc>()
                                                        .add(
                                                          DownSyncGetBatchSizeEvent(
                                                            appConfiguration: [
                                                              appConfiguration,
                                                            ],
                                                            projectId: context
                                                                .projectId,
                                                            boundaries: context
                                                                .read<
                                                                    BoundaryBloc>()
                                                                .state
                                                                .selectedLastLevelBoundaries,
                                                            pendingSyncCount:
                                                                pendingSyncCount,
                                                          ),
                                                        );
                                                  // [Comment] ROUTING BRANCH 2: User is a Health Facility Worker AND has internet.
                                                  } else if (isOnline &&
                                                      isHealthFacilityWorkerOnly) {
                                                    LocalizationParams()
                                                        .setModule(
                                                            'boundary', true);
                                                    context
                                                        .read<
                                                            LocalizationBloc>()
                                                        .add(LocalizationEvent
                                                            .onUpdateLocalizationIndex(
                                                                index: appConfiguration
                                                                    .languages!
                                                                    .indexWhere((element) =>
                                                                        element
                                                                            .value ==
                                                                        AppSharedPreferences()
                                                                            .getSelectedLocale),
                                                                code:
                                                                    setLocale));
                                                    Future.delayed(
                                                        const Duration(
                                                            milliseconds: 10),
                                                        () {
                                                      // [Comment] Facility workers don't download households; they download "Referrals" (patients sent to the clinic).
                                                      context
                                                          .read<
                                                              HFReferralDownSyncBloc>()
                                                          .add(
                                                            HFReferralDownSyncStartEvent(
                                                              projectId: context
                                                                  .projectId,
                                                              appConfiguration: [
                                                                appConfiguration,
                                                              ],
                                                            ),
                                                          );
                                                    });
                                                  // [Comment] ROUTING BRANCH 3: The user is OFFLINE.
                                                  } else {
                                                    clickedStatus.value = true;
                                                    LocalizationParams()
                                                        .setModule(
                                                            'boundary', true);
                                                    context.read<LocalizationBloc>().add(LocalizationEvent.onUpdateLocalizationIndex(
                                                        index: appConfiguration
                                                            .languages!
                                                            .indexWhere((element) =>
                                                                element.value ==
                                                                AppSharedPreferences()
                                                                    .getSelectedLocale),
                                                        code: AppSharedPreferences()
                                                            .getSelectedLocale!));
                                                    // [Comment] Since they are offline, they can't download anything. Skip the download screens and go straight to the Home dashboard.
                                                    context.router.replaceAll(
                                                        [HomeRoute()]);
                                                  }
                                                }
                                              }
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                  ]),
                            ),
                            // [Comment] Slivers are scrollable areas in Flutter. We use them here to make the form scrollable if the device screen is small.
                            slivers: [
                              SliverToBoxAdapter(
                                // [Comment] Wraps the form inside the app's standardized card design.
                                child: DigitCard(
                                  margin: const EdgeInsets.all(spacer2),
                                  // [Comment] Disables internal scrolling for the card since the parent 'ScrollableContent' handles it.
                                  scrollPhysics:
                                      const NeverScrollableScrollPhysics(),
                                  children: [
                                    // [Comment] Dynamically builds a list of widgets (dropdown menus) based on how many boundary levels exist (e.g., State -> District -> Block -> Ward).
                                    ListView.builder(
                                      // [Comment] Forces the ListView to only take up as much vertical space as its children need.
                                      shrinkWrap: true,
                                      // Critical fix
                                      // [Comment] Prevents the ListView from competing with the outer scroll view.
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      // [Comment] We add +1 to the length to create an empty space at the very bottom of the list.
                                      itemCount: labelList.length + 1,
                                      itemBuilder: (context, labelIndex) {
                                        // [Comment] If we have reached the extra +1 index, render an empty box for padding/whitespace.
                                        if (labelIndex == labelList.length) {
                                          // Return a SizedBox for whitespace after the last item
                                          return const SizedBox(
                                              height: spacer2 *
                                                  1); // Adjust height as needed
                                        }

                                        // [Comment] Get the name of the current boundary level being rendered (e.g., 'district').
                                        final label =
                                            labelList.elementAt(labelIndex);

                                        // [Comment] THE FILTERING LOGIC: This creates the "Cascading Dropdown" effect.
                                        final filteredItems =
                                            state.boundaryList.where((element) {
                                          // [Comment] Step 1: Ensure this boundary item actually belongs to the current level (e.g., don't show Wards in the District dropdown).
                                          if (element.label != label)
                                            return false;
                                          // [Comment] Step 2: If this is the absolute top level (e.g., State), show all options. There is no parent to filter by.
                                          if (labelIndex == 0) return true;
                                          
                                          // [Comment] Step 3: Find out what the user selected in the dropdown directly ABOVE this one (the Parent).
                                          final parentIndex = labelIndex - 1;

                                          final parentBoundaryEntry = state
                                              .selectedBoundaryMap.entries
                                              .elementAtOrNull(parentIndex);
                                          final parentBoundary =
                                              parentBoundaryEntry?.value;
                                          
                                          // [Comment] If the user hasn't selected a parent yet, this dropdown should remain empty.
                                          if (parentBoundary == null)
                                            return false;

                                          // [Comment] Step 4: 'materializedPathList' is a database trick. It contains the codes of all parents. 
                                          // [Comment] E.g., a Ward's path might be ["STATE_A", "DISTRICT_B"]. We check if it contains the selected parent's code.
                                          if (element.materializedPathList
                                              .contains(parentBoundary.code)) {
                                            return true; // [Comment] Keep it in the list!
                                          }

                                          return false; // [Comment] Discard it. It belongs to a different parent.
                                        }).toList();

                                        // [Comment] Check if this specific dropdown is the lowest level of the hierarchy (e.g., Ward/Village).
                                        final isLastLevel =
                                            labelIndex == labelList.length - 1;

                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 0, vertical: spacer2),
                                          // [Comment] Wraps the UI widget so it connects to the reactive form system we built earlier.
                                          child: ReactiveWrapperField(
                                            formControlName: label,
                                            // [Comment] Defines the red error text that shows if the user tries to submit without selecting this.
                                            validationMessages: {
                                              "required": (control) {
                                                return localizations.translate(
                                                  i18.common.corecommonRequired,
                                                );
                                              }
                                            },
                                            // [Comment] LabeledField provides the text title above the dropdown (e.g., "District *").
                                            builder: (field) => LabeledField(
                                              capitalizedFirstLetter: false,
                                              label: localizations.translate(
                                                  '${envConfig.variables.hierarchyType}_$label'),
                                              // isRequired: true,
                                              // [Comment] Determine if we should draw the red asterisk (*). Distributors must fill everything; Facility workers only need the top level.
                                              isRequired: isDistributor ||
                                                  labelIndex == 0,
                                              // [Comment] Branching UI: We render a totally different widget if it's the last level.
                                              child: isLastLevel
                                                  // [Comment] TRUE (Last Level): Render a Multi-Select Dropdown. Users can work in multiple villages at once.
                                                  ? MultiSelectDropDown(
                                                      sentenceCaseEnabled:
                                                          false,
                                                      // [Comment] Pull the maximum allowed selections from the server config (e.g., max 5 wards).
                                                      maxItems: appConfiguration
                                                              .boundaryLastLevelMaxSelection ??
                                                          1,
                                                      // [Comment] Show a toast message if they try to select more than the allowed maximum.
                                                      maxItemWarningCallback:
                                                          () {
                                                        Toast.showToast(
                                                          context,
                                                          message: localizations
                                                              .translate(i18
                                                                  .common
                                                                  .maxBoundarySelectionReached),
                                                          type: ToastType.info,
                                                        );
                                                      },
                                                      // [Comment] Lock this dropdown if the parent dropdown above it hasn't been filled out yet.
                                                      isDisabled: labelIndex !=
                                                              0 &&
                                                          formControls[labelList[
                                                                      labelIndex -
                                                                          1]]
                                                                  ?.value ==
                                                              null,
                                                      emptyItemText:
                                                          localizations
                                                              .translate(
                                                        i18.common.noMatchFound,
                                                      ),
                                                      errorMessage: form
                                                              .control(label)
                                                              .hasErrors
                                                          ? localizations
                                                              .translate(
                                                              i18.common
                                                                  .corecommonRequired,
                                                            )
                                                          : null,
                                                      // [Comment] Map the filtered list of boundaries into the standard dropdown item format.
                                                      options: filteredItems
                                                          .map(
                                                              (e) =>
                                                                  DropdownItem(
                                                                    name: localizations.translate(
                                                                        e.code ??
                                                                            'No Value'),
                                                                    code:
                                                                        e.code ??
                                                                            '',
                                                                  ))
                                                          .toList(),
                                                      // [Comment] Read from the BLoC state to pre-select any items the user already clicked.
                                                      initialOptions:
                                                          filteredItems
                                                              .where((e) => state
                                                                  .selectedLastLevelBoundaries
                                                                  .any((s) =>
                                                                      s.code ==
                                                                      e.code))
                                                              .map((e) =>
                                                                  DropdownItem(
                                                                    name: localizations.translate(
                                                                        e.code ??
                                                                            'No Value'),
                                                                    code:
                                                                        e.code ??
                                                                            '',
                                                                  ))
                                                              .toList(),
                                                      // [Comment] What happens when the user clicks an option:
                                                      onOptionSelected:
                                                          (selectedValues) {
                                                        // [Comment] Convert the raw selected codes back into full BoundaryModel objects.
                                                        final boundaries =
                                                            selectedValues
                                                                .map((v) =>
                                                                    filteredItems
                                                                        .firstWhere(
                                                                      (b) =>
                                                                          b.code ==
                                                                          v.code,
                                                                    ))
                                                                .toList();
                                                        // [Comment] Update the reactive form control so validation passes.
                                                        (formControls[label]
                                                                as FormControl<
                                                                    List<
                                                                        BoundaryModel>>)
                                                            .updateValue(boundaries
                                                                    .isNotEmpty
                                                                ? boundaries
                                                                : null);
                                                        // [Comment] Inform the BLoC so it can update the global state and save these selections.
                                                        context
                                                            .read<
                                                                BoundaryBloc>()
                                                            .add(
                                                              BoundaryMultiSelectEvent(
                                                                label: label,
                                                                selectedBoundaries:
                                                                    boundaries,
                                                              ),
                                                            );
                                                      },
                                                    )
                                                  // [Comment] FALSE (Not Last Level): Render a standard, single-select Dropdown.
                                                  : DigitDropdown<
                                                      BoundaryModel>(
                                                      onTap: () {},
                                                      // [Comment] Lock this dropdown if the parent dropdown is empty.
                                                      isDisabled: labelIndex !=
                                                              0 &&
                                                          formControls[labelList[
                                                                      labelIndex -
                                                                          1]]
                                                                  ?.value ==
                                                              null,
                                                      sentenceCaseEnabled:
                                                          false,
                                                      // [Comment] Map the available options for this level.
                                                      items: filteredItems
                                                          .map((e) => DropdownItem(
                                                              name: localizations
                                                                  .translate(e
                                                                          .code ??
                                                                      'No Value'),
                                                              code:
                                                                  e.code ?? ''))
                                                          .toList(),
                                                      // [Comment] What happens when the user selects a parent boundary:
                                                      onSelect: (value) {
                                                        // [Comment] Find the full BoundaryModel for the item they clicked.
                                                        final selectedBoundary =
                                                            filteredItems.firstWhere(
                                                                (boundary) =>
                                                                    boundary
                                                                        .code ==
                                                                    value.code);

                                                        // Only reset children if value actually changed
                                                        // [Comment] Optimization: If they clicked the exact same District they already had selected, do nothing.
                                                        final previousValue =
                                                            state.selectedBoundaryMap[
                                                                label];
                                                        if (previousValue
                                                                ?.code ==
                                                            selectedBoundary
                                                                .code) {
                                                          return;
                                                        }

                                                        // [Comment] Dispatch an event to the Boundary BLoC to fetch any sub-boundaries (children) for the newly selected boundary.
                                                        context
                                                            .read<
                                                                BoundaryBloc>()
                                                            .add(
                                                              BoundarySearchEvent(
                                                                boundaryNum:
                                                                    (selectedBoundary)
                                                                        .boundaryNum!,
                                                                code:
                                                                    (selectedBoundary)
                                                                        .code!,
                                                              ),
                                                            );

                                                        // [Comment] Dispatch another event to officially record this boundary as the "selected" one for this specific level.
                                                        context
                                                            .read<
                                                                BoundaryBloc>()
                                                            .add(
                                                              BoundarySelectEvent(
                                                                label: label,
                                                                selectedBoundary:
                                                                    selectedBoundary,
                                                              ),
                                                            );
                                                            
                                                        // [Comment] Update the reactive form control so the UI recognizes that a valid option has been chosen.
                                                        formControls[label]
                                                            ?.updateValue(
                                                                selectedBoundary);
                                                                
                                                        // [Comment] Critical step: Because the parent changed, wipe out any old selections in the child dropdowns below this one.
                                                        resetChildDropdowns(
                                                            label, state);
                                                      },
                                                      
                                                      // [Comment] What happens when the user clears or changes the dropdown text:
                                                      onChange: (value) {
                                                        // [Comment] If the user deletes their selection (makes it empty):
                                                        if (value.isEmpty) {
                                                          // [Comment] If this is the top-level dropdown (e.g., State):
                                                          if (labelIndex == 0) {
                                                            // [Comment] Clear the form control value entirely.
                                                            formControls[label]
                                                                ?.updateValue(
                                                                    null);
                                                            // [Comment] Wipe out all dropdowns below it.
                                                            resetChildDropdowns(
                                                                label, state);
                                                          } else {
                                                            // [Comment] If it's a lower-level dropdown, tell the UI to refresh and reset dropdowns starting from the parent above this one.
                                                            setState(() {
                                                              resetChildDropdowns(
                                                                  labelList.elementAt(
                                                                      labelIndex -
                                                                          1),
                                                                  state);
                                                            });
                                                          }
                                                        }
                                                      },
                                                      
                                                      // [Comment] The text to show if the filtered list has 0 options.
                                                      emptyItemText:
                                                          localizations
                                                              .translate(i18
                                                                  .common
                                                                  .noMatchFound),
                                                                  
                                                      // [Comment] Links the red validation error message directly to the reactive form's error state.
                                                      errorMessage: form
                                                              .control(label)
                                                              .hasErrors
                                                          ? localizations
                                                              .translate(
                                                              i18.common
                                                                  .corecommonRequired,
                                                            )
                                                          : null,
                                                          
                                                      // [Comment] Determines what option is visually highlighted/selected when the dropdown opens, based on the form's current value.
                                                      selectedOption: formControls[
                                                                      label]
                                                                  ?.value
                                                                  ?.code !=
                                                              null
                                                          ? DropdownItem(
                                                              name: localizations
                                                                  .translate(formControls[
                                                                          label]!
                                                                      .value!
                                                                      .code!),
                                                              code: formControls[
                                                                      label]!
                                                                  .value!
                                                                  .code!)
                                                          : null,
                                                    ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              )
                            ]),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      }),
    );
  }

  /// ============================================================
  /// resetChildDropdowns Method
  /// ============================================================
  /// Called when user selects a boundary at any level
  /// 
  /// PURPOSE:
  /// When you select a parent boundary, all child boundaries must be cleared
  /// because the child list changes based on parent selection
  /// 
  /// EXAMPLE:
  /// - User selects State: "Kwara"
  /// - All Districts are filtered to show only those in Kwara
  /// - Previous Block and Ward selections must be cleared
  /// - User selects Block: "Ilorin East"  
  /// - All Wards are filtered to show only those in Ilorin East
  /// - Previous Ward selections must be cleared
  /// ============================================================
  void resetChildDropdowns(String parentLabel, BoundaryState state) {
    // Step 1: Get all boundary level names
    final labelList = state.selectedBoundaryMap.keys.toList();
    
    // Step 2: Find the index of the parent boundary level
    // Example: if parent is "block", find its index in the list
    final parentIndex = labelList.indexOf(parentLabel);
    
    // Step 3: Cache the least level boundaries for localization
    if (state.boundaryList.isNotEmpty) {
      leastLevelBoundaries = (state.boundaryList.map((e) => e.code!).toList());
      LocalizationParams()
          .setCode(state.boundaryList.map((e) => e.code!).toList());
    }
    
    // Step 4: Clear all child boundary selections
    // Loop through all levels AFTER the parent level
    for (int i = parentIndex + 1; i < labelList.length; i++) {
      final label = labelList[i];
      // Set the child control value to null (clear selection)
      formControls[label]?.updateValue(null);
    }
    
    // Step 5: Clear multi-select state at the deepest level
    // When parent changes, previously selected child boundaries are invalid
    context.read<BoundaryBloc>().add(
          BoundaryMultiSelectEvent(
            label: labelList.last,
            selectedBoundaries: [],
          ),
        );
  }

  /// ============================================================
  /// buildForm Method
  /// ============================================================
  /// Creates the reactive form with all boundary level dropdowns
  /// 
  /// FORM STRUCTURE:
  /// - For each boundary level EXCEPT the last: Single selection (BoundaryModel)
  /// - For the LAST/DEEPEST level: Multi-selection (List<BoundaryModel>)
  /// 
  /// WHY MULTI-SELECT AT LAST LEVEL?
  /// - Users can select multiple wards/villages
  /// - Allows downloading beneficiary data for multiple boundaries at once
  /// 
  /// EXAMPLE:
  /// Level 0 (State): Kwara [Single Select]
  /// Level 1 (District): Ilorin [Single Select]
  /// Level 2 (Block): Ilorin East [Single Select]
  /// Level 3 (Ward): Wards A, B, C [Multi Select]
  /// ============================================================
  FormGroup buildForm(BoundaryState state, AppConfiguration appConfiguration) {
    // Step 1: Clear previous form controls
    formControls = {};
    
    // Step 2: Get all boundary level names from the state
    // Example: ['state', 'district', 'block', 'ward']
    final labelList = state.selectedBoundaryMap.keys.toList();
    
    // Step 3: Prepare localization codes for all boundary options
    if (state.boundaryList.isNotEmpty) {
      // Get all boundary codes (e.g., 'KW', 'ILO', etc.)
      final finalCodes = state.boundaryList.map((e) => e.code!).toList();

      // Get all boundary level labels with hierarchy type prefix
      final labelCodeList = state.selectedBoundaryMap.keys
          .map((key) => '${envConfig.variables.hierarchyType}_$key')
          .toList();

      // Combine all codes for localization
      final combinedCodes = [
        ...finalCodes,
        ...labelCodeList,
        i18.common.coreCommonSubmit,
        i18.common.maxBoundarySelectionReached
      ];

      // Update localization with all these codes
      LocalizationParams().setCode(combinedCodes);
      context.read<LocalizationBloc>().add(
          LocalizationEvent.onUpdateLocalizationIndex(
              index: appConfiguration.languages!.indexWhere((element) =>
                  element.value == AppSharedPreferences().getSelectedLocale),
              code: setLocale));
    }
    
    // Step 4: Build form controls for each boundary level
    for (int i = 0; i < labelList.length; i++) {
      final label = labelList[i];
      // Check if this is the last/deepest level (e.g., Ward)
      final isLastLevel = i == labelList.length - 1;

      if (isLastLevel) {
        // LAST LEVEL = Multi-select dropdown
        // User can select multiple wards/villages
        formControls[label] = FormControl<List<BoundaryModel>>(
          value: state.selectedLastLevelBoundaries.isNotEmpty
              ? state.selectedLastLevelBoundaries
              : null,
        );
      } else {
        // NOT LAST LEVEL = Single-select dropdown
        // User selects one state, one district, one block, etc.
        formControls[label] = FormControl<BoundaryModel>(
          value: state.selectedBoundaryMap[label],
        );
      }
    }

    // Step 5: Return the complete form group with all controls
    return fb.group(formControls);
  }

  /// ============================================================
  /// validateAllBoundarySelection Method
  /// ============================================================
  /// Validates boundary selections based on user role
  /// 
  /// VALIDATION RULES:
  /// - DISTRIBUTOR: All levels are REQUIRED
  /// - HEALTH FACILITY WORKER: Only Level 0 (State) is REQUIRED
  /// - Others: No validation (all optional)
  /// ============================================================
  bool validateAllBoundarySelection({
    required bool isDistributor,
    required bool isHealthFacilityWorker,
  }) {
    final entries = formControls.entries.toList();
    bool hasError = false;

    for (int index = 0; index < entries.length; index++) {
      final formControl = entries[index].value;
      
      // Step 1: Determine if this field is required
      // For Distributors: all fields are required
      // For Health Facility Workers: only the first field (level 0) is required
      final isRequired = isDistributor || index == 0;

      // Step 2: Check if required field has no value
      if (isRequired && formControl.value == null) {
        // Mark the control as having an error
        formControl.setErrors({'': true});
        hasError = true;
      }
    }

    // Return true if ANY error found, false if all valid
    return hasError;
  }

  /// ============================================================
  /// listenToSyncCount Method
  /// ============================================================
  /// Listens for changes in pending sync count
  /// Used to display warning if there's pending data to sync
  /// ============================================================
  void listenToSyncCount() async {
    syncSubscription = context.syncCount().listen((state) {
      state.maybeWhen(
          orElse: () {},
          pendingSync: (count) {
            // Update UI when sync count changes
            setState(() {
              pendingSyncCount = count;
            });
          });
    });
  }
}
