// GENERATED using mason_cli
// [Comment] Core Dart libraries for asynchronous tasks (Futures/Streams), JSON parsing, and core language features.
import 'dart:async';
import 'dart:convert';
import 'dart:core';

// [Comment] Third-party package to check if the device has an active internet connection (WiFi/Cellular).
import 'package:connectivity_plus/connectivity_plus.dart';
// [Comment] Imports for the specific data models and repositories used in this enterprise application.
import 'package:digit_data_model/data/repositories/package_repository/remote/stock.dart';
import 'package:digit_data_model/data_model.dart';
import 'package:digit_data_model/models/entities/attendance_log.dart';
import 'package:digit_data_model/models/entities/attendance_register.dart';
import 'package:digit_data_model/models/entities/user_action.dart';
import 'package:digit_dss/digit_dss.dart';
import 'package:digit_ui_components/utils/app_logger.dart';
// [Comment] Core Flutter framework imports for UI and foundational classes.
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// [Comment] State management library. This allows the separation of business logic from the UI.
import 'package:flutter_bloc/flutter_bloc.dart';
// [Comment] Code generation tool for creating immutable classes and unions (safer state management).
import 'package:freezed_annotation/freezed_annotation.dart';
// [Comment] Isar is a high-performance local NoSQL database for Flutter (crucial for offline-first apps).
import 'package:isar/isar.dart';
// [Comment] Utility for converting text casing (e.g., camelCase to snake_case).
import 'package:recase/recase.dart';
// [Comment] Utility for storing small, persistent key-value pairs (like user preferences) on the device.
import 'package:shared_preferences/shared_preferences.dart';
// [Comment] Specific domain modules for forms and data tracking.
import 'package:survey_form/survey_form.dart';
import 'package:transit_post/data/repositories/local/user_action.dart';
import 'package:transit_post/data/repositories/remote/user_action.dart';

// [Comment] Relative imports for the app's internal configuration, databases, models, and helper tools.
import '../../../models/app_config/app_config_model.dart' as app_configuration;
import '../../data/local_store/no_sql/schema/app_configuration.dart';
import '../../data/local_store/no_sql/schema/row_versions.dart';
import '../../data/local_store/no_sql/schema/service_registry.dart';
import '../../data/local_store/secure_store/secure_store.dart';
import '../../data/repositories/remote/bandwidth_check.dart';
import '../../data/repositories/remote/mdms.dart';
import '../../models/app_config/app_config_model.dart';
import '../../models/auth/auth_model.dart';
import '../../models/downsync/downsync.dart';
import '../../models/entities/roles_type.dart';
import '../../utils/background_service.dart';
import '../../utils/download_image.dart';
import '../../utils/environment_config.dart';
import '../../utils/least_level_boundary_singleton.dart';
import '../../utils/stock_calculation_utils.dart';
import '../../utils/utils.dart';
import '../auth/auth.dart';
import '../push_notification/push_notification.dart';

// [Comment] Connects this file to the auto-generated code created by the 'freezed' package.
part 'project.freezed.dart';

// [Comment] Creates a convenient, shorter alias for the tool used to send out new states to the UI.
typedef ProjectEmitter = Emitter<ProjectState>;

/// ============================================================
/// ProjectBloc - Manages Project Lifecycle and Data Synchronization
/// ============================================================
/// This BLoC handles:
/// 1. Project initialization when app starts
/// 2. Loading projects assigned to the logged-in user
/// 3. Fetching related data (facilities, staff, boundaries, resources)
/// 4. Managing online/offline scenarios
/// 5. Handling automatic project selection (if only 1 project exists)
/// 6. Silent stock synchronization after project selection
/// ============================================================
// [Comment] The main BLoC class. It takes in ProjectEvents (inputs) and outputs ProjectStates (UI updates).
class ProjectBloc extends Bloc<ProjectEvent, ProjectState> {
  // [Comment] Secure storage instance for handling sensitive tokens or IDs.
  final LocalSecureStore localSecureStore;
  // [Comment] The local offline Isar database instance.
  final Isar isar;
  // [Comment] Repository for Master Data Management System (fetching system-wide configs).
  final MdmsRepository mdmsRepository;

  // [Comment] Tool to check the current internet speed to optimize download batch sizes.
  final BandwidthCheckRepository bandwidthCheckRepository;

  /// Project Staff Repositories
  // [Comment] Notice the pattern: Almost everything has a Remote (API) and Local (Database) repository. 
  // [Comment] This dual setup is the backbone of the offline-first architecture.
  final RemoteRepository<ProjectStaffModel, ProjectStaffSearchModel>
      projectStaffRemoteRepository;
  final LocalRepository<ProjectStaffModel, ProjectStaffSearchModel>
      projectStaffLocalRepository;

  /// Project Repositories
  final RemoteRepository<ProjectModel, ProjectSearchModel>
      projectRemoteRepository;
  final LocalRepository<ProjectModel, ProjectSearchModel>
      projectLocalRepository;

  // [Comment] Repositories for managing who is supposed to be working (Registers) and who actually showed up (Logs).
  final RemoteRepository<AttendanceRegisterModel, AttendanceRegisterSearchModel>
      attendanceRemoteRepository;
  final LocalRepository<AttendanceRegisterModel, AttendanceRegisterSearchModel>
      attendanceLocalRepository;
  final RemoteRepository<IndividualModel, IndividualSearchModel>
      individualRemoteRepository;
  final LocalRepository<AttendanceLogModel, AttendanceLogSearchModel>
      attendanceLogLocalRepository;
  final RemoteRepository<AttendanceLogModel, AttendanceLogSearchModel>
      attendanceLogRemoteRepository;
  final LocalRepository<IndividualModel, IndividualSearchModel>
      individualLocalRepository;

  /// Project Facility Repositories
  // [Comment] Repositories linking physical locations (clinics, camps) to specific projects.
  final RemoteRepository<ProjectFacilityModel, ProjectFacilitySearchModel>
      projectFacilityRemoteRepository;
  final LocalRepository<ProjectFacilityModel, ProjectFacilitySearchModel>
      projectFacilityLocalRepository;

  /// Facility Repositories
  final RemoteRepository<FacilityModel, FacilitySearchModel>
      facilityRemoteRepository;
  final LocalRepository<FacilityModel, FacilitySearchModel>
      facilityLocalRepository;

  /// Stock Repositories
  // [Comment] Repositories for managing physical inventory (medicines, bednets, etc.).
  final RemoteRepository<StockModel, StockSearchModel> stockRemoteRepository;
  final LocalRepository<StockModel, StockSearchModel> stockLocalRepository;
  // [Comment] Tracks the progress of background data syncing to prevent re-downloading identical data.
  final LocalRepository<DownsyncModel, DownsyncSearchModel>
      downSyncLocalRepository;
  // [Comment] Repositories for logging and auditing user actions (e.g., calculating stock balances).
  final UserActionLocalRepository userActionLocalRepository;
  final UserActionRemoteRepository userActionRemoteRepository;

  /// Service Definition Repositories
  // [Comment] Defines the rules and configurations for specific tasks/services in a project.
  final RemoteRepository<ServiceDefinitionModel, ServiceDefinitionSearchModel>
      serviceDefinitionRemoteRepository;
  final LocalRepository<ServiceDefinitionModel, ServiceDefinitionSearchModel>
      serviceDefinitionLocalRepository;

  ///Boundary Resource Repositories
  // [Comment] Repositories for geographic mapping data (States, Districts, Villages).
  final RemoteRepository<BoundaryModel, BoundarySearchModel>
      boundaryRemoteRepository;
  final LocalRepository<BoundaryModel, BoundarySearchModel>
      boundaryLocalRepository;

  /// Project Resource Repositories
  final RemoteRepository<ProjectResourceModel, ProjectResourceSearchModel>
      projectResourceRemoteRepository;
  final LocalRepository<ProjectResourceModel, ProjectResourceSearchModel>
      projectResourceLocalRepository;

  /// Product Variant Repositories
  // [Comment] Manages the exact specifications of items (e.g., "Paracetamol 500mg").
  final RemoteRepository<ProductVariantModel, ProductVariantSearchModel>
      productVariantRemoteRepository;
  final LocalRepository<ProductVariantModel, ProductVariantSearchModel>
      productVariantLocalRepository;
  // [Comment] Repository specifically for generating data for supervisor analytics dashboards.
  final DashboardRemoteRepository dashboardRemoteRepository;
  
  // [Comment] The visual context, allowing the Bloc to access UI-level information like user roles.
  BuildContext context;

  // [Comment] The Constructor. All the dependencies declared above are injected here when the Bloc is created.
  ProjectBloc({
    LocalSecureStore? localSecureStore,
    required this.bandwidthCheckRepository,
    required this.projectStaffRemoteRepository,
    required this.projectRemoteRepository,
    required this.projectStaffLocalRepository,
    required this.projectLocalRepository,
    required this.projectFacilityRemoteRepository,
    required this.projectFacilityLocalRepository,
    required this.facilityRemoteRepository,
    required this.facilityLocalRepository,
    required this.stockRemoteRepository,
    required this.stockLocalRepository,
    required this.serviceDefinitionRemoteRepository,
    required this.boundaryRemoteRepository,
    required this.boundaryLocalRepository,
    required this.isar,
    required this.serviceDefinitionLocalRepository,
    required this.projectResourceLocalRepository,
    required this.projectResourceRemoteRepository,
    required this.productVariantLocalRepository,
    required this.productVariantRemoteRepository,
    required this.mdmsRepository,
    required this.attendanceLocalRepository,
    required this.attendanceRemoteRepository,
    required this.individualLocalRepository,
    required this.individualRemoteRepository,
    required this.attendanceLogLocalRepository,
    required this.attendanceLogRemoteRepository,
    required this.dashboardRemoteRepository,
    required this.downSyncLocalRepository,
    required this.userActionLocalRepository,
    required this.userActionRemoteRepository,
    required this.context,
  })  : localSecureStore = localSecureStore ?? LocalSecureStore.instance, // [Comment] Use provided secure store or get the default instance.
        super(const ProjectState()) { // [Comment] Initialize the Bloc with an empty, default state.
    // Register event handlers
    // When ProjectInitializeEvent is triggered, call _handleProjectInit
    // [Comment] This tells the BLoC: "If the UI fires 'ProjectInitializeEvent', run the '_handleProjectInit' function."
    on(_handleProjectInit);
    // When ProjectSelectProjectEvent is triggered, call _handleProjectSelection
    // [Comment] This tells the BLoC: "If the UI fires 'ProjectSelectProjectEvent', run the '_handleProjectSelection' function."
    on(_handleProjectSelection);
  }

  /// ============================================================
  /// EVENT HANDLER 1: _handleProjectInit
  /// ============================================================
  /// Called when the app first loads or when ProjectInitializeEvent is triggered
  /// 
  /// FLOW:
  /// 1. Emit loading state
  /// 2. Check device connectivity (Online/Offline)
  /// 3. Check if project setup is already complete
  /// 4. Route to online or offline loading based on connectivity
  /// ============================================================
  FutureOr<void> _handleProjectInit(
    ProjectInitializeEvent event,
    ProjectEmitter emit,
  ) async {
    // Step 1: Show loading indicator to user
    // [Comment] Immediately tell the UI to render a loading spinner while we process the initialization logic.
    emit(const ProjectState(
      loading: true,
      projects: [],
      selectedProject: null,
    ));

  // Step 2: Check if device has internet connection (WiFi or Mobile)
    // [Comment] Asynchronously queries the device's operating system to see the current active network types.
    final connectivityResult = await (Connectivity().checkConnectivity());

    // [Comment] Logs the network status to the app's internal logger, which is useful for debugging sync issues.
    AppLogger.instance.info(
      'Connectivity Result: $connectivityResult',
      title: 'ProjectBloc',
    );

    // Step 3: Determine if device is online
    // Device is considered online if it has either WiFi or Mobile data
    // [Comment] Creates a boolean flag to easily check if we have any valid internet connection to hit the APIs.
    final isOnline = connectivityResult.contains(ConnectivityResult.wifi) ||
        connectivityResult.contains(ConnectivityResult.mobile);
    
    // Step 4: Retrieve previously selected project from secure storage
    // [Comment] Reads from the encrypted local storage to see if the user was already working on a specific project before closing the app.
    final selectedProject = await localSecureStore.selectedProject;
    
    // Step 5: Check if project setup (downloading all required data) is already complete
    // If a project has been selected before and all data is downloaded, 
    // skip the online download process
    // [Comment] Looks up a specific boolean flag associated with the project ID. This prevents the app from re-downloading heavy resources if they were already downloaded completely.
    final isProjectSetUpComplete = await localSecureStore
        .isProjectSetUpComplete(selectedProject?.id ?? "noProjectId");

    // Step 6: Route to appropriate loading strategy
    // If ONLINE and NOT yet set up → fetch fresh data from server (_loadOnline)
    // If OFFLINE or already set up → load from local database (_loadOffline)
    // [Comment] The core routing logic. Prioritize local data if setup is complete to save time and bandwidth, even if online.
    if (isOnline && !isProjectSetUpComplete) {
      // [Comment] We have internet and we are missing data. Go to the server.
      await _loadOnline(emit);
    } else {
      // [Comment] We either have no internet, or we already have all the data we need. Read from the local disk.
      await _loadOffline(emit);
    }
  }

  /// ============================================================
  /// LOAD ONLINE: Fetch All Project Data from Server
  /// ============================================================
  /// Called when:
  /// - Device is ONLINE
  /// - Project setup is NOT yet complete
  /// 
  /// PROCESS:
  /// 1. Get batch size based on device bandwidth
  /// 2. Fetch Project Staff records for current user
  /// 3. For each Project Staff, fetch assigned Projects
  /// 4. Download Facilities, Product Variants, Service Definitions
  /// 5. Store everything locally in the database
  /// 
  /// IF ONLY 1 PROJECT EXISTS:
  /// - It's automatically selected at the end
  /// ============================================================
  FutureOr<void> _loadOnline(ProjectEmitter emit) async {
    // Step 1: Determine optimal batch size based on device bandwidth
    // This ensures smooth downloading without overwhelming the device
    // [Comment] Calculates how many records to fetch per API call. If the internet is fast, it might fetch 100 at a time; if slow, maybe 20.
    final batchSize = await _getBatchSize();
    
    // Step 2: Get the current logged-in user's information
    // [Comment] Fetches the user's profile from secure storage to know *who* is making the request.
    final userObject = await localSecureStore.userRequestModel;
    final uuid = userObject?.uuid; // User's unique identifier

    // Step 3: Fetch ProjectStaff records
    // ProjectStaff = links between a user and their assigned projects
    List<ProjectStaffModel> projectStaffList;
    try {
      // Search server for all ProjectStaff records where the staff ID matches current user
      // [Comment] Makes an API call asking: "Give me the assignments for the user with this specific UUID."
      projectStaffList = await projectStaffRemoteRepository.search(
        ProjectStaffSearchModel(staffId: [uuid.toString()]),
      );
    } catch (error) {
      // If fetching ProjectStaff fails, emit error state
      // [Comment] If the API call fails (e.g., server down), update the UI to stop loading and show a specific 'projectStaff' error.
      emit(
        state.copyWith(
          projects: [],
          loading: false,
          syncError: ProjectSyncErrorType.projectStaff,
        ),
      );

      return; // [Comment] Exit the function immediately; we can't proceed without knowing the user's projects.
    }

    // Step 4: Remove duplicate ProjectStaff records (keep only unique ones by ID)
    // [Comment] Cleans the data. Sometimes backend APIs return duplicate entries; this ensures we only process unique assignments.
    projectStaffList.removeDuplicates((e) => e.id);

    // Step 5: If no ProjectStaff records found, user has no projects assigned
    if (projectStaffList.isEmpty) {
      // [Comment] The user successfully connected, but the server says they have no work assigned. Show them an empty list.
      emit(const ProjectState(
        projects: [],
        loading: false,
        selectedProject: null,
        syncError: null,
      ));

      return; // [Comment] Exit, as there are no projects to fetch additional data for.
    }

    // Step 6: For each ProjectStaff record, fetch the actual Project details
    List<ProjectModel> projects = [];
    for (final projectStaff in projectStaffList) {
      // Store ProjectStaff locally
      // [Comment] We just fetched this assignment from the server. Now, save it to the local Isar database for offline use.
      // [Comment] 'createOpLog: false' means "Don't sync this back to the server, it's already from the server."
      await projectStaffLocalRepository.create(
        projectStaff,
        createOpLog: false,
      );

      // Fetch the actual Project using projectStaff's projectId
      List<ProjectModel> staffProjects;
      try {
        // [Comment] Now that we know the ID of the assigned project, we ask the API for the full project details (Name, Dates, etc.).
        staffProjects = await projectRemoteRepository.search(
          ProjectSearchModel(
            id: projectStaff.projectId,
            tenantId: projectStaff.tenantId,
          ),
        );
      } catch (_) {
        // If fetching Projects fails, emit error state
        // [Comment] If this specific API fails, stop loading and flag a 'project' sync error.
        emit(state.copyWith(
          loading: false,
          syncError: ProjectSyncErrorType.project,
        ));

        return; // [Comment] Exit the function.
      }

      // Add these projects to the list
      // [Comment] Append the newly fetched project details to our growing list of assigned projects.
      projects.addAll(staffProjects);
    }

    // Step 7: Remove duplicate Projects (keep only unique ones by ID)
    // [Comment] Cleans the project list to ensure we don't display the same project twice in the UI.
    projects.removeDuplicates((e) => e.id);

    // Step 8: Store all Projects locally in the database
    for (final project in projects) {
      // [Comment] Saves the full project details into the local offline database for future use without internet.
      await projectLocalRepository.create(
        project,
        createOpLog: false,
      );
    }

    // Step 9: If projects exist, download all related data
    if (projects.isNotEmpty) {
      // 9a: Download Facilities (health centers, clinics, etc.)
      try {
        // [Comment] Downloads the physical locations (hospitals/warehouses) attached to these projects using the calculated batchSize.
        await _loadFacilities(projects, batchSize);
      } catch (_) {
        // [Comment] Fails gracefully if facility download breaks.
        emit(
          state.copyWith(
            loading: false,
            syncError: ProjectSyncErrorType.facilities,
          ),
        );
        return;
      }

      // 9b: Download Product Variants (medicines, supplies, etc.)
      try {
        // [Comment] Downloads the specific inventory items (e.g., specific vaccines or tools) required for these projects.
        await _loadProductVariants(projects);
      } catch (_) {
        // [Comment] Fails gracefully if product variant download breaks.
        emit(
          state.copyWith(
            projects: [],
            loading: false,
            syncError: ProjectSyncErrorType.productVariants,
          ),
        );
        return;
      }
      try {
        // 9c: Download Service Definitions (what services are offered)
        // [Comment] Downloads the rules/definitions for tasks the user will perform (like "Registering a patient" or "Issuing a bednet").
        await _loadServiceDefinition(projects);
      } catch (_) {
        // [Comment] Fails gracefully if service definition download breaks.
        emit(
          state.copyWith(
            projects: [],
            loading: false,
            syncError: ProjectSyncErrorType.serviceDefinitions,
          ),
        );
        return;
      }
      try {
        // 9d: Download Project Type information
        // [Comment] Calls the Master Data Management System (MDMS) API. This system holds global configurations for the app.
        // [Comment] Specifically, it asks for the 'HCM-PROJECT-TYPES' module, which dictates how projects are structured.
        final projectTypes = await mdmsRepository.searchProjectType(
          envConfig.variables.mdmsApiPath,
          MdmsRequestModel(
            mdmsCriteria: MdmsCriteriaModel(
              tenantId: envConfig.variables.tenantId,
              moduleDetails: [
                const MdmsModuleDetailModel(
                  moduleName: 'HCM-PROJECT-TYPES',
                  masterDetails: [MdmsMasterDetailModel('projectTypes')],
                ),
              ],
            ),
          ).toJson(),
        );

        // [Comment] Saves this global configuration into the local Isar database.
        await mdmsRepository.writeToProjectTypeDB(
          projectTypes,
          isar,
        );

        // [Comment] Figures out which specific "Project Type Rule" applies to the first project in our downloaded list.
        final resolvedProjectTypeId = resolveProjectTypeId(projects.first);

        // [Comment] Updates the state to include this specific Project Type configuration so the UI knows how to render itself.
        emit(state.copyWith(
          projectType: projectTypes.projectTypeWrapper?.projectTypes
              .where((element) => element.id == resolvedProjectTypeId)
              .toList()
              .firstOrNull,
        ));
      } catch (_) {} // [Comment] Empty catch block: If MDMS fails, it silently ignores it instead of failing the entire sync process.
    }

  // Step 10: Emit final state with all loaded projects
    // [Comment] The heavy lifting of downloading projects and their dependencies is done. Send the populated list to the UI.
    emit(ProjectState(
      projects: projects,
      loading: false,
      syncError: null,
    ));

    // Step 11: AUTO-SELECT if only ONE project exists
    // This allows users with single project to skip the project selection screen
    // [Comment] A major UX improvement. If the worker is only assigned to "Malaria Campaign 2026", don't make them click it on a list. Automatically trigger the selection event.
    if (projects.length == 1) {
      add(ProjectSelectProjectEvent(projects.first));
    }
  }

  /// ============================================================
  /// LOAD OFFLINE: Load Projects from Local Database
  /// ============================================================
  /// Called when:
  /// - Device is OFFLINE
  /// - Or project setup is already complete
  /// 
  /// PROCESS:
  /// 1. Query all projects from local database
  /// 2. Fetch least level boundaries from local storage
  /// 3. Restore boundary singleton with cached boundaries
  /// ============================================================
  FutureOr<void> _loadOffline(ProjectEmitter emit) async {
    // Step 1: Load all projects from local database for current tenant
    // [Comment] Queries the local Isar database. 'tenantId' ensures a user in "State A" doesn't see "State B" projects if devices are shared.
    final projects = await projectLocalRepository.search(
      ProjectSearchModel(
        tenantId: envConfig.variables.tenantId,
      ),
    );

    // Step 2: Remove duplicate projects
    // [Comment] Ensures a clean UI by stripping any duplicate database entries.
    projects.removeDuplicates((element) => element.id);

    // Step 3: Retrieve the previously selected project (if any)
    // [Comment] Reads from secure storage to remember exactly where the user left off in their previous session.
    final selectedProject = await localSecureStore.selectedProject;
    
    // Step 4: Emit projects from local storage
    // [Comment] Instantly updates the UI with the cached projects. No waiting for network calls.
    emit(
      ProjectState(
        loading: false,
        projects: projects,
        selectedProject: selectedProject,
      ),
    );

    // Step 5: Load all boundaries from local storage
    // An empty BoundarySearchModel fetches ALL boundaries without any filters
    // This ensures the complete dataset is available for boundary selection later
    /*The retrieved boundaries are then processed to find the least level boundaries and set them in the singleton.*/
    // [Comment] Boundaries are geographic units (Province -> District -> Village). We pull all of them from the local DB.
    final boundaries = await boundaryLocalRepository.search(
      BoundarySearchModel(),
    );
    // [Comment] A 'Singleton' is a globally accessible variable. By putting the lowest-level boundaries (e.g., villages) here, forms and maps across the app can access them instantly without re-querying the database.
    LeastLevelBoundarySingleton()
        .setBoundary(boundaries: findLeastLevelBoundaries(boundaries));
  }

  // [Comment] This function fetches the link between a Project and the physical Facilities (Hospitals/Warehouses) it uses.
  FutureOr<void> _loadProjectFacilities(ProjectModel project) async {
    final userObject = await localSecureStore.userRequestModel;
    // [Comment] Finds out at what geographic level this project operates (e.g., is it a 'District' level project?).
    final assignedBoundaryType = project.address?.boundaryType;
    List<String>? boundaryTypes;

    if (assignedBoundaryType != null) {
      // [Comment] Pulls the app's configuration to understand how geographic levels relate to each other (the hierarchy).
      final configs = await isar.appConfigurations.where().findAll();
      final boundaryRelationships = configs.firstOrNull?.boundaryRelationship;
      String parentBoundaryType = "";
      String childBoundaryType = "";
      String subChildBoundaryType = "";

      if (boundaryRelationships != null) {
        // [Comment] Finds the exact configuration for the current project's boundary level.
        final match = boundaryRelationships
            .where((e) => e.boundaryType == assignedBoundaryType)
            .firstOrNull;

        if (match != null) {
          // [Comment] Identifies the level immediately above (Parent) and immediately below (Child) the current level.
          parentBoundaryType = (match.parentBoundaryType.isNotEmpty)
              ? match.parentBoundaryType
              : "";
          childBoundaryType = (match.childBoundaryTypes.isNotEmpty)
              ? match.childBoundaryTypes.first
              : "";
          boundaryTypes = [
            if (match.parentBoundaryType.isNotEmpty) match.parentBoundaryType,
            match.boundaryType,
            if (match.childBoundaryTypes.isNotEmpty)
              match.childBoundaryTypes.first,
          ];
        }

// Adding this to get two levels up and 2 levels down
// [Comment] Health campaigns need deep context. A District supervisor needs visibility into Blocks (1 down) and Villages (2 down), plus the State (1 up).
        boundaryTypes ??= [];

        // [Comment] Find the relationships for the Parent level.
        final match1 = boundaryRelationships
            .where((e) => e.boundaryType == parentBoundaryType)
            .firstOrNull;

        // [Comment] Find the relationships for the Child level.
        final match2 = boundaryRelationships
            .where((e) => e.boundaryType == childBoundaryType)
            .firstOrNull;

        if (match1 != null) {
          // [Comment] Add the Parent's Parent (2 levels up) to the list of boundaries to fetch.
          boundaryTypes.addAll([
            if (match1.parentBoundaryType.isNotEmpty) match1.parentBoundaryType,
          ]);

          final match3 = boundaryRelationships
              .where((e) => e.boundaryType == match1.parentBoundaryType)
              .firstOrNull;
          if (match3 != null) {
            boundaryTypes.addAll([
              if (match3.parentBoundaryType.isNotEmpty)
                match3.parentBoundaryType,
            ]);
          }
        }

        if (match2 != null) {
          // [Comment] Identify the Child's Child (2 levels down).
          subChildBoundaryType = (match2.childBoundaryTypes.isNotEmpty)
              ? match2.childBoundaryTypes.first
              : "";

          final match4 = boundaryRelationships
              .where((e) => e.boundaryType == subChildBoundaryType)
              .firstOrNull;

          if (match4 != null) {
            // [Comment] Add the Child's Child (2 levels down) to the list.
            boundaryTypes.addAll([
              if (match4.childBoundaryTypes.isNotEmpty)
                match4.childBoundaryTypes.first,
            ]);
          }
        }
      }

      // [Comment] Fallback: If no hierarchy is defined, just use the exact level the project is assigned to.
      boundaryTypes ??= [assignedBoundaryType];
    }

    // [Comment] Ask the server for all Facilities that fall within these calculated geographic boundaries for this specific project.
    final projectFacilities = await projectFacilityRemoteRepository.search(
      ProjectFacilitySearchModel(
        projectId: [project.id],
        boundaryTypes: boundaryTypes,
      ),
    );

    // [Comment] Save these facility links locally so they work offline.
    await projectFacilityLocalRepository.bulkCreate(projectFacilities);

    // Register notification token with current level facility IDs
    // [Comment] Out of all the downloaded facilities, find the ones the user is *currently* physically stationed at.
    final currentFacilityIds = projectFacilities
        .where((pf) {
          final facilityLevel = pf.additionalFields?.fields
              .where((f) => f.key == 'facilityLevel')
              .firstOrNull
              ?.value;
          return facilityLevel == 'current';
        })
        .map((pf) => pf.facilityId)
        .toList();

    if (currentFacilityIds.isNotEmpty) {
      // [Comment] If they are stationed at a facility, we need to register their device for Push Notifications.
      // [Comment] That way, if a truck arrives with stock at *their* facility, their tablet dings.
      final serviceRegistry = await isar.serviceRegistrys.where().findAll();
      final apiEndPoint = Constants.getNotificationEndPoint(
        serviceRegistry: serviceRegistry,
        service: 'NOTIFICATION',
        action: ApiOperation.register.toValue(),
        entityName: 'NotificationToken',
      );

      if (apiEndPoint.isNotEmpty) {
        // [Comment] Fires an event to a different BLoC (PushNotificationBloc) to handle sending the device token to the server.
        context.read<PushNotificationBloc>().add(
              PushNotificationEvent.registerToken(
                  apiEndPoint: apiEndPoint,
                  facilityIds: currentFacilityIds,
                  userObject: userObject),
            );
      }
    }
  }

  // [Comment] This function fetches the actual details (Name, Capacity, Address) of the facilities identified above.
  FutureOr<void> _loadFacilities(
      List<ProjectModel> projects, int batchSize) async {
    // [Comment] Asks the server for facility details. 'batchSize' prevents the API from crashing if there are thousands of clinics.
    final facilities = await facilityRemoteRepository.search(
      FacilitySearchModel(tenantId: envConfig.variables.tenantId),
      limit: batchSize,
    );

    // [Comment] Save the facility details to the local offline database.
    await facilityLocalRepository.bulkCreate(facilities);
  }

  // [Comment] Service Definitions describe the actual *work* that happens in a project (e.g., "Screening", "Distribution").
  FutureOr<void> _loadServiceDefinition(List<ProjectModel> projects) async {
    final configs = await isar.appConfigurations.where().findAll();
    final userObject = await localSecureStore.userRequestModel;
    List<String> codes = [];
    
    // [Comment] Loop through every role the current user has (e.g., "Nurse", "Supervisor").
    for (UserRoleModel elements in userObject!.roles) {
      // [Comment] Loop through the types of checklists configured for the app.
      configs.first.checklistTypes?.map((e) => e.code).forEach((element) {
        // [Comment] Loop through the projects.
        for (final project in projects) {
          // [Comment] Combine Project Name + Checklist Type + User Role to create a unique query string.
          // [Comment] Example: "Malaria2026.InventoryCheck.WAREHOUSE_MANAGER"
          // [Comment] This ensures the app only downloads the specific forms/rules this user actually needs.
          codes.add(
            '${project.name}.$element.${elements.code.snakeCase.toUpperCase()}',
          );
        }
      });
    }

    // [Comment] Fetch the rules for those specific generated codes from the server.
    final serviceDefinition = await serviceDefinitionRemoteRepository
        .search(ServiceDefinitionSearchModel(
      tenantId: envConfig.variables.tenantId,
      code: codes,
    ));

    // [Comment] Save those rules locally so forms can be rendered entirely offline.
    for (var element in serviceDefinition) {
      await serviceDefinitionLocalRepository.create(
        element,
        createOpLog: false,
      );
    }
  }

  // [Comment] This function downloads the specific inventory items (like "Paracetamol 500mg" or "Mosquito Net Type A") required for the projects.
  FutureOr<void> _loadProductVariants(List<ProjectModel> projects) async {
    // [Comment] Loop through every project the user is assigned to.
    for (final project in projects) {
      // [Comment] Ask the server: "What resources/items are assigned to this specific project ID?"
      final projectResources = await projectResourceRemoteRepository.search(
        ProjectResourceSearchModel(projectId: [project.id]),
      );

      // [Comment] Loop through the resources returned by the server for this project.
      for (final projectResource in projectResources) {
        // [Comment] Save the link between the project and the resource to the local offline database.
        // [Comment] 'createOpLog: false' means we don't need to sync this back to the server.
        await projectResourceLocalRepository.create(
          projectResource,
          createOpLog: false,
        );

        // [Comment] Now ask the server for the exact details of that physical item (the "Product Variant").
        final productVariants = await productVariantRemoteRepository.search(
          ProductVariantSearchModel(
            id: [projectResource.resource.productVariantId],
          ),
        );

        // [Comment] Loop through the item details (usually just one per resource, but the API returns a list).
        for (final productVariant in productVariants) {
          // [Comment] Save the actual item details into the local database so inventory forms can read them offline.
          await productVariantLocalRepository.create(
            productVariant,
            createOpLog: false,
          );
        }
      }
    }
  }

  // [Comment] This helper function processes raw attendance records to download physical signatures drawn by users.
  Future<List<AttendanceLogModel>> _updateLogsData(
      List<AttendanceLogModel> logs) async {
    // [Comment] Create an empty list to hold the logs after we finish processing them.
    List<AttendanceLogModel> updatedLogs = [];
    
    // [Comment] Loop through every individual attendance log provided.
    for (var log in logs) {
      // [Comment] Extract the 'additionalDetails' JSON object, which holds custom metadata about the check-in.
      var additionalDetails = log.additionalDetails;
      
      // [Comment] Check three things: 1. Are there details? 2. Is this marked as requiring a signature? 3. Does it have a file ID for that signature?
      if (additionalDetails != null &&
          additionalDetails['isFirstSignature'] == "true" &&
          additionalDetails['signatureFileStoreId'] != null) {
        
        // [Comment] Get the specific file ID from the server where the user's drawn signature is stored.
        String signatureFileStoreId = additionalDetails['signatureFileStoreId'];
        
        // [Comment] Use a helper class to actually download the image file and convert it into a Base64 string.
        // [Comment] A Base64 string is just a way to represent an image as pure text.
        String signatureBase64 =
            await DownloadImage.downloadSignature(signatureFileStoreId);
            
        // [Comment] Inject that text-based image data directly back into the log's metadata map.
        // [Comment] By saving the image as text inside the database, supervisors can view the signature later even with zero internet.
        additionalDetails['signatureData'] = signatureBase64;
      }
      
      // [Comment] Clone the original log, replace its old metadata with our new updated metadata, and add it to our list.
      updatedLogs.add(log.copyWith(additionalDetails: additionalDetails));
    }
    
    // [Comment] Return the fully processed list of logs back to the caller.
    return updatedLogs;
  }

  /// ============================================================
  /// EVENT HANDLER 2: _handleProjectSelection
  /// ============================================================
  /// Called when user selects a project from the project list
  /// OR automatically called if only one project exists
  /// 
  /// WHAT HAPPENS:
  /// 1. Check user role and fetch attendance registers if applicable
  /// 2. Fetch boundaries for the selected project
  /// 3. Validate and fetch row versions to check if data needs syncing
  /// 4. Load project facilities (health centers at different levels)
  /// 5. Trigger silent stock download in background
  /// 6. Emit final state with selected project
  /// 
  /// ROLE-BASED BEHAVIOR:
  /// - District Supervisor / Team Supervisor: Fetch attendance registers based on staffId
  /// - Distributor: Fetch attendance registers based on attendeeId (team members)
  /// - Health Facility Worker: Skip attendance register loading
  /// ============================================================
  // [Comment] This massive function triggers when a user actually clicks on a project card to open it.
  Future<void> _handleProjectSelection(
    ProjectSelectProjectEvent event,
    ProjectEmitter emit,
  ) async {
    // Step 1: Emit loading state
    // [Comment] Tell the UI to show a full-screen loading spinner because setting up a workspace takes time.
    emit(state.copyWith(loading: true, syncError: null));

    // Step 2: Fetch boundaries data for the selected project
    List<BoundaryModel> boundaries;
    try {
      // Step 3: Check if current user is a SUPERVISOR or DISTRIBUTOR
      // These roles need to fetch Attendance Registers (team/project staff records)
      try {
        // [Comment] Checks the user's assigned role. Only specific managerial roles are allowed to see attendance data.
        if (context.loggedInUserRoles
            .where(
              (role) =>
                  role.code == RolesType.districtSupervisor.toValue() ||
                  role.code ==
                      RolesType.distributor
                          .toValue() || // NOTE: Distributor also fetches registers for getting his team members (Non-Mobile users)
                  role.code == RolesType.teamSupervisor.toValue(),
            )
            .toList()
            .isNotEmpty) {
          // Get the current user's individual ID
          // [Comment] Grabs the unique ID of the person holding the tablet.
          final loggedInIndividualId = await localSecureStore.userIndividualId;
          late final List<AttendanceRegisterModel> attendanceRegisters;

          // Step 4a: For SUPERVISORS (District/Team), fetch their team's attendance registers
          if (context.loggedInUserRoles
              .where(
                (role) =>
                    role.code == RolesType.districtSupervisor.toValue() ||
                    role.code == RolesType.teamSupervisor.toValue(),
              )
              .toList()
              .isNotEmpty) {
            // [Comment] Supervisors request attendance sheets based on THEIR ID (`staffId`), meaning "give me the registers I manage."
            attendanceRegisters = await attendanceRemoteRepository.search(
              AttendanceRegisterSearchModel(
                staffId: loggedInIndividualId,
                referenceId: event.model.id,
                localityCode: event.model.address?.boundary,
              ),
            );
          } else {
            // Step 4b: For DISTRIBUTORS, fetch attendance registers of their team members
            // [Comment] Distributors might manage community workers without phones. They request registers based on `attendeeId` to find the teams they are a part of.
            attendanceRegisters = await attendanceRemoteRepository.search(
              AttendanceRegisterSearchModel(
                  attendeeId: loggedInIndividualId,
                  // Modified attendance search to fetch tagged attendees for non-mobile users
                  includeTaggedAttendees: true),
            );
          }
          // [Comment] Save those attendance sheets locally.
          await attendanceLocalRepository.bulkCreate(attendanceRegisters);
          
          for (final register in attendanceRegisters) {
            if (register.attendees != null &&
                (register.attendees ?? []).isNotEmpty) {
              try {
                // [Comment] Look at the people assigned to the register, and download their actual profiles (Names, Ages, etc.).
                final individuals = await individualRemoteRepository.search(
                  IndividualSearchModel(
                    id: register.attendees!
                        .map((e) => e.individualId!)
                        .toList(),
                  ),
                );
                await individualLocalRepository.bulkCreate(individuals);
                
                // [Comment] If they are a supervisor, they also get the actual check-in/check-out timestamps (AttendanceLogs).
                if (context.loggedInUserRoles
                    .where(
                      (role) =>
                          role.code == RolesType.districtSupervisor.toValue() ||
                          role.code == RolesType.teamSupervisor.toValue(),
                    )
                    .toList()
                    .isNotEmpty) {
                  final logs = await attendanceLogRemoteRepository.search(
                    AttendanceLogSearchModel(
                      registerId: register.id,
                    ),
                  );
                  // [Comment] Run the helper function from earlier to download their physical signature images.
                  List<AttendanceLogModel> updatedLogs =
                      await _updateLogsData(logs);
                  await attendanceLogLocalRepository.bulkCreate(updatedLogs);
                }
              } catch (_) {
                // [Comment] Graceful failure if attendance data crashes.
                emit(state.copyWith(
                  projects: [],
                  loading: false,
                  syncError: ProjectSyncErrorType.attendance,
                ));
                return;
              }
            }
          }
        }
      } catch (_) {
        emit(state.copyWith(
          loading: false,
          syncError: ProjectSyncErrorType.attendance,
        ));
        return;
      }
      
      // --- DASHBOARD ANALYTICS LOGIC ---
      try {
        // [Comment] Calculate the exact millisecond timestamps for midnight today and 11:59 PM tonight.
        final startDate = DateTime(
                DateTime.now().year, DateTime.now().month, DateTime.now().day)
            .toLocal()
            .millisecondsSinceEpoch;
        final endDate = DateTime(DateTime.now().year, DateTime.now().month,
                DateTime.now().day, 23, 59)
            .toLocal()
            .millisecondsSinceEpoch;
            
        // [Comment] Fetch the dashboard configuration rules from the local database.
        final serviceRegistry = await isar.serviceRegistrys.where().findAll();
        final dashboardConfig = await isar.dashboardConfigSchemaLists
            .where()
            .filter()
            .dashboardConfigsIsNotNull()
            .dashboardConfigsIsNotEmpty()
            .findAll();
        final dashboardActionPath = Constants.getEndPoint(
            serviceRegistry: serviceRegistry,
            service: DashboardResponseModel.schemaName.toUpperCase(),
            action: ApiOperation.search.toValue(),
            entityName: DashboardResponseModel.schemaName);

        final resolvedProjectType = _getResolvedProjectType(event.model);
        final filteredDashboardConfig = filterDashboardConfig(
            dashboardConfig.isNotEmpty
                ? dashboardConfig.first.dashboardConfigs
                : null,
            resolvedProjectType?.code ?? "");

        // [Comment] Check if this specific project type is configured to show a dashboard (charts/graphs) to the user.
        if (filteredDashboardConfig.isNotEmpty &&
            filteredDashboardConfig.first?.enableDashboard == true &&
            filteredDashboardConfig.first?.charts != null) {
              
          // [Comment] Gather the IDs of everyone the logged-in user is supervising.
          final loggedInIndividualId = await localSecureStore.userIndividualId;
          final registers = await attendanceLocalRepository.search(
            AttendanceRegisterSearchModel(
              staffId: loggedInIndividualId,
              referenceId: event.model.id,
            ),
          );
          List<String> attendeesIndividualIds = [];
          for (var r in registers) {
            r.attendees?.where((a) => a.individualId != null).forEach((att) {
              attendeesIndividualIds.add(att.individualId.toString());
            });
          }
          final individuals =
              await individualLocalRepository.search(IndividualSearchModel(
            id: attendeesIndividualIds,
          ));
          final userUUIDList = individuals
              .where((ind) => ind.userUuid != null)
              .map((i) => i.userUuid.toString())
              .toList();
              
          // [Comment] Trigger a background process to fetch the daily performance metrics (e.g., "households visited today") for those specific users.
          await processDashboardConfig(
            dashboardConfig.first.dashboardConfigs
                    ?.where((config) =>
                        config.projectTypeId == event.model.projectTypeId ||
                        config.projectTypeCode == event.model.projectType)
                    .first
                    .charts ??
                [],
            startDate,
            endDate,
            isar,
            DateTime.now(),
            dashboardRemoteRepository,
            dashboardActionPath.trim().isNotEmpty
                ? dashboardActionPath
                : Constants.dashboardAnalyticsPath,
            envConfig.variables.tenantId,
            event.model.id,
            userUUIDList,
          );
        }
      } catch (e) {
        debugPrint(e.toString()); // [Comment] If dashboard generation fails, just print it. Don't crash the project selection.
      }

      // --- DYNAMIC FORMS LOGIC ---
      try {
        // [Comment] Fetch the JSON blueprint for the forms/screens the user will see in this project.
        final formConfigResult = await mdmsRepository.searchMDMS(
          envConfig.variables.mdmsApiPath,
          MdmsRequestModel(
            mdmsCriteria: MdmsCriteriaModel(
              tenantId: envConfig.variables.tenantId,
              moduleDetails: [
                MdmsModuleDetailModel(
                  moduleName: 'HCM-ADMIN-CONSOLE',
                  masterDetails: [
                    MdmsMasterDetailModel(
                      'FormConfig',
                      filter:
                          "[?(@.project=='${event.model.referenceID}' && @.isSelected==true)]",
                    ),
                  ],
                ),
              ],
            ),
          ).toJson(),
        );

        final formConfigs = formConfigResult['HCM-ADMIN-CONSOLE']['FormConfig'];

        // [Comment] Look through the downloaded form blueprints and fetch the dropdown menu options (Enums) required to fill them out.
        for (final config in formConfigs) {
          await enrichFormSchemasWithEnumsForForms(config);
        }
      } catch (e) {
        emit(
          state.copyWith(
            selectedProject: event.model,
            loading: false,
            syncError: ProjectSyncErrorType.appConfig,
          ),
        );
        if (kDebugMode) {
          debugPrint(e.toString());
        }
        return;
      }

      // --- BOUNDARY VERSION CONTROL LOGIC ---
      // [Comment] Check if the global "map" of the area (boundaries) has been updated on the server.
      final configResult = await mdmsRepository.searchAppConfig(
        envConfig.variables.mdmsApiPath,
        MdmsRequestModel(
          mdmsCriteria: MdmsCriteriaModel(
            tenantId: envConfig.variables.tenantId,
            moduleDetails: [
              const MdmsModuleDetailModel(
                moduleName: 'module-version',
                masterDetails: [
                  MdmsMasterDetailModel('ROW_VERSIONS'), // [Comment] Think of ROW_VERSIONS like a Git commit hash.
                ],
              ),
            ],
          ),
        ).toJson(),
      );

      final projectType = await mdmsRepository.searchProjectType(
        envConfig.variables.mdmsApiPath,
        MdmsRequestModel(
          mdmsCriteria: MdmsCriteriaModel(
            tenantId: envConfig.variables.tenantId,
            moduleDetails: [
              const MdmsModuleDetailModel(
                moduleName: 'HCM-PROJECT-TYPES',
                masterDetails: [MdmsMasterDetailModel('projectTypes')],
              ),
            ],
          ),
        ).toJson(),
      );

      await mdmsRepository.writeToProjectTypeDB(
        projectType,
        isar,
      );

      final resolvedProjectTypeId = resolveProjectTypeId(event.model);

      final selectedProjectType = projectType.projectTypeWrapper?.projectTypes
          .where((element) => element.id == resolvedProjectTypeId)
          .toList()
          .firstOrNull;
          
      // [Comment] Determine if there is currently an active "Cycle" (e.g., "Malaria Campaign Week 1").
      final currentRunningCycle = selectedProjectType?.cycles
          ?.where(
            (e) =>
                (e.startDate!) < DateTime.now().millisecondsSinceEpoch &&
                (e.endDate!) > DateTime.now().millisecondsSinceEpoch,
            // Return null when no matching cycle is found
          )
          .firstOrNull;

      final cycles = List<Cycle>.from(
        selectedProjectType?.cycles ?? [],
      );
      cycles.sort((a, b) => a.id.compareTo(b.id));

      final reqProjectType = selectedProjectType?.copyWith(cycles: cycles);

      // [Comment] Look at the local version of the boundary map data saved on the phone.
      final rowversionList = await isar.rowVersionLists
          .filter()
          .moduleEqualTo('egov-location')
          .findAll();

      // [Comment] Look at the remote version of the boundary map data sent by the server.
      final serverVersion = configResult.rowVersions?.rowVersionslist
          ?.where(
            (element) => element.module == 'egov-location',
          )
          .toList()
          .firstOrNull
          ?.version;
      final boundaryRefetched = await localSecureStore.boundaryRefetched;

      // [Comment] If the local map is outdated compared to the server map (OR if we forced a refetch).
      if (rowversionList.firstOrNull?.version != serverVersion ||
          boundaryRefetched) {
            
        // [Comment] Download the fresh map boundaries from the server.
        boundaries = await boundaryRemoteRepository.search(
          BoundarySearchModel(
            boundaryType: event.model.address?.boundaryType,
            codes: event.model.address?.boundary,
          ),
        );
        // [Comment] Save the fresh boundaries, mark the project as selected, and update the local version number.
        await boundaryLocalRepository.bulkCreate(boundaries);
        await localSecureStore.setSelectedProject(event.model);
        await localSecureStore.setSelectedProjectType(reqProjectType);
        await localSecureStore.setBoundaryRefetch(false);
        final List<RowVersionList> rowVersionList = [];

        final data = (configResult).rowVersions?.rowVersionslist;

        for (final element in data ?? <app_configuration.RowVersions>[]) {
          final rowVersion = RowVersionList();
          rowVersion.module = element.module;
          rowVersion.version = element.version;
          rowVersionList.add(rowVersion);
        }
        
        // [Comment] Safely clear the old version history and write the new version into the database synchronously.
        isar.writeTxnSync(() {
          isar.rowVersionLists.clearSync();

          isar.rowVersionLists.putAllSync(rowVersionList);
        });
      } else {
        // [Comment] The local map version matches the server! Just read the boundaries from the phone.
        boundaries = await boundaryLocalRepository.search(
          BoundarySearchModel(
            boundaryType: event.model.address?.boundaryType,
            codes: event.model.address?.boundary,
          ),
        );
        if (boundaries.isEmpty) {
          // [Comment] Fallback: If it matches but the database is mysteriously empty, download them anyway.
          boundaries = await boundaryRemoteRepository.search(
            BoundarySearchModel(
              boundaryType: event.model.address?.boundaryType,
              codes: event.model.address?.boundary,
            ),
          );
          if (boundaries.isEmpty) {
            emit(
              state.copyWith(
                selectedProject: event.model,
                loading: false,
                syncError: ProjectSyncErrorType.boundary,
              ),
            );
            return;
          }
        }
        await boundaryLocalRepository.bulkCreate(boundaries);
        LeastLevelBoundarySingleton()
            .setBoundary(boundaries: findLeastLevelBoundaries(boundaries));
        await localSecureStore.setSelectedProject(event.model);
        await localSecureStore.setSelectedProjectType(reqProjectType);
      }
      
      // [Comment] Success! Mark the setup for this project as totally complete in secure storage.
      await localSecureStore.setProjectSetUpComplete(event.model.id, true);
    } catch (_) {
      emit(state.copyWith(
        selectedProject: event.model,
        projects: [],
        loading: false,
        syncError: ProjectSyncErrorType.boundary,
      ));
      return;
    }

    // Create useraction for device switch
    try {
      // [Comment] For security/auditing: logs an event if the worker logged in on a brand new tablet today.
      await _createUserActionForDeviceSwitch(event.model);
    } catch (error) {
      AppLogger.instance.error(
        title: 'ProjectBloc',
        message: '$error',
      );
    }

    // Load project facilities after project selection
    try {
      // [Comment] Triggers the facility/hospital loading helper method we documented in Part 3.
      await _loadProjectFacilities(event.model);
    } catch (_) {
      emit(state.copyWith(
        selectedProject: event.model,
        loading: false,
        syncError: ProjectSyncErrorType.projectFacilities,
      ));
      return;
    }

    try {
      // Trigger silent stock downsync after project facilities are loaded
      // [Comment] Fires off a background process to download all the inventory levels. "Silent" means it won't block the UI.
      await _silentStockDownSync(event.model);
    } catch (_) {
      emit(state.copyWith(
        selectedProject: event.model,
        loading: false,
        syncError: ProjectSyncErrorType.stockDownsync,
      ));
      return;
    }

    final getSelectedProject = await localSecureStore.selectedProject;

    // [Comment] The marathon is over. Tell the UI to remove the loading spinner and render the main Project Screen!
    emit(state.copyWith(
      selectedProject: getSelectedProject,
      loading: false,
      syncError: null,
    ));
  }

  /// Silently downloads dispatched stock from server without UI dialogs.
  /// Runs in the background after project selection.
  // [Comment] This function downloads inventory/stock records from the server in the background.
  // [Comment] "Silent" means it doesn't show a loading spinner on the screen. The user can start using the app while this finishes.
  Future<void> _silentStockDownSync(ProjectModel project) async {
    try {
      // [Comment] Generate unique keys to track sync progress for this specific project and user in local storage.
      final localityKey = 'stock_${project.id}';
      final userObject = await localSecureStore.userRequestModel;
      if (userObject == null) return; // [Comment] Fail safely if no user is found.

      final prefs = await SharedPreferences.getInstance();
      final stockSyncUserKey = 'stock_sync_user_$localityKey';
      final lastSyncedUserUuid = prefs.getString(stockSyncUserKey);

      final userRoles = userObject.roles.map((e) => e.code);

      // [Comment] Fetch the list of facilities attached to this project from the local database.
      final projectFacilities = await projectFacilityLocalRepository.search(
        ProjectFacilitySearchModel(projectId: [project.id]),
      );

      // Filter to only include facilities where facilityLevel is 'current'
      // [Comment] Narrow down the list to ONLY the physical locations where this specific user actually works right now.
      final currentFacilities = projectFacilities.where((pf) {
        final facilityLevel = pf.additionalFields?.fields
            .where((f) => f.key == 'facilityLevel')
            .firstOrNull
            ?.value;
        return facilityLevel == null || facilityLevel == 'current';
      }).toList();

      // [Comment] Find out exactly what *types* of inventory (Product Variants) this project is allowed to use.
      final projectResources = await projectResourceLocalRepository.search(
        ProjectResourceSearchModel(projectId: [project.id]),
      );
      final productVariantIds = projectResources
          .map((pr) => pr.resource.productVariantId)
          .whereType<String>()
          .toSet()
          .toList();

      // --- IDENTIFY THE RECEIVER ---
      // [Comment] Decide *who* the inventory belongs to based on the user's role.
      List<String> receiverIds = [];
      if (userRoles.contains(RolesType.healthFacilitySupervisor.toValue())) {
        // [Comment] If they manage a clinic, the inventory belongs to the Clinic ID.
        receiverIds = currentFacilities.map((e) => e.facilityId).toList();
      } else if (userRoles.contains(RolesType.warehouseManager.toValue())) {
        // [Comment] If they manage a warehouse, the inventory belongs to the Warehouse ID.
        receiverIds = currentFacilities.map((e) => e.facilityId).toList();
      } else if (userRoles.contains(RolesType.communityDistributor.toValue()) ||
          userRoles.contains(RolesType.distributor.toValue())) {
        // [Comment] If they are a mobile worker walking between houses, the inventory is carried in their backpack. It belongs to their personal UUID.
        receiverIds = [userObject.uuid];
      }

      if (receiverIds.isEmpty) return; // [Comment] If no valid ID is found, stop syncing.

      final stockSearchModel = StockSearchModel(
        receiverId: receiverIds.first,
        senderId: receiverIds.first,
      );

      // --- SYNC TIMESTAMPS ---
      // [Comment] Check the local database to see exactly when we last successfully downloaded stock.
      final existingDownSyncData =
          await downSyncLocalRepository.search(DownsyncSearchModel(
        locality: localityKey,
      ));

      final int? lastSyncedTime;
      // [Comment] Security/Data Integrity Check: Did a DIFFERENT user just log into this tablet?
      if (lastSyncedUserUuid != null && lastSyncedUserUuid != userObject.uuid) {
        // Different user logged in — force full re-sync from epoch
        // [Comment] Yes. Set the timestamp to 0 (the beginning of time) to force a total re-download, preventing User B from seeing User A's stock.
        lastSyncedTime = 0;
      } else {
        // Fresh install (no prior sync) or same user — use stored sync time
        // [Comment] Same user. Only download records created *after* the 'lastSyncedTime' to save data bandwidth.
        lastSyncedTime = existingDownSyncData.isEmpty
            ? null
            : existingDownSyncData.first.lastSyncedTime;
      }

      // [Comment] Initialize the sync tracking record if it doesn't exist yet.
      if (existingDownSyncData.isEmpty) {
        await downSyncLocalRepository.create(DownsyncModel(
          offset: 0,
          limit: 50,
          lastSyncedTime: lastSyncedTime,
          totalCount: 0,
          locality: localityKey,
        ));
      }

      // [Comment] Ask the server: "How many *new* stock records exist for me since my last sync?"
      final totalCount = await (stockRemoteRepository as StockRemoteRepository)
          .fetchTotalCount(
        stockSearchModel,
        offSet: 0,
        lastSyncedTime: lastSyncedTime,
      );

      // [Comment] If the server says there are 0 new records, we are already up to date.
      if (totalCount <= 0) {
        final localStocks = await stockLocalRepository.search(
          StockSearchModel(receiverId: receiverIds.first),
        );
        // [Comment] Run a helper method to ensure any facilities mentioned in existing local stocks are also downloaded.
        await _downsyncFacilitiesForDistributorReceivedStocks(
          projectId: project.id,
          userObject: userObject,
          userRoles: userRoles,
          stockEntries: localStocks,
        );
        // [Comment] Save the current user's ID to shared preferences to track who logged in last.
        await prefs.setString(stockSyncUserKey, userObject.uuid);
        return; // [Comment] Stop execution. We are fully synced.
      }

      // --- PAGINATED DOWNLOAD LOOP ---
      // [Comment] We have new records to download. Set a batch size of 50 to prevent crashing the app.
      const batchSize = 50;
      int offset = 0;
      int syncedCount = 0;
      final downsyncedStocks = <String, StockModel>{};
      final currentSyncTime = DateTime.now().millisecondsSinceEpoch;

      // [Comment] Keep looping and downloading chunks of 50 until we have fetched all `totalCount` records.
      while (syncedCount < totalCount) {
        // [Comment] Fetch the next batch of 50 records from the server.
        final stockEntries = await stockRemoteRepository.search(
          stockSearchModel,
          offSet: offset,
          limit: batchSize,
          lastSyncedTime: lastSyncedTime,
        );

        if (stockEntries.isEmpty) break; // [Comment] Failsafe: break the loop if the server suddenly returns nothing.

        // [Comment] Save the downloaded batch to the local Isar database.
        await stockLocalRepository.bulkCreate(stockEntries);
        for (final stock in stockEntries) {
          downsyncedStocks[stock.clientReferenceId] = stock;
        }

        // [Comment] Update our sync tracker in the local database so if the app crashes right now, it knows where to resume later.
        await downSyncLocalRepository.update(DownsyncModel(
          offset: 0,
          limit: batchSize,
          lastSyncedTime: currentSyncTime,
          totalCount: totalCount,
          locality: localityKey,
        ));

        // [Comment] Increase our counters to grab the *next* batch of 50 on the next loop iteration.
        offset += stockEntries.length;
        syncedCount += stockEntries.length;
      }

      // [Comment] The loop is done. Save the user ID.
      await prefs.setString(stockSyncUserKey, userObject.uuid);

      // [Comment] Ensure we have the facility details for any new stock we just downloaded.
      await _downsyncFacilitiesForDistributorReceivedStocks(
        projectId: project.id,
        userObject: userObject,
        userRoles: userRoles,
        stockEntries: downsyncedStocks.values.toList(),
      );

      // [Comment] Calculate the current "Stock on Hand" mathematically by adding up all the receipts and subtracting all the dispatches we just downloaded.
      await downSyncStockBalances(project.id);

      // After stock download, calculate and create/update UserAction balance records
      // await _createStockBalanceUserActions(
      //   project: project,
      //   receiverIds: receiverIds,
      //   productVariantIds: productVariantIds,
      //   userRoles: userRoles,
      //   userObject: userObject,
      // );

      // [Comment] Log a success message for developers showing exactly how many records were fetched.
      debugPrint(
          'SILENT_STOCK_DOWNSYNC: Completed. Synced $syncedCount/$totalCount');
    } catch (e) {
      debugPrint('SILENT_STOCK_DOWNSYNC: Error - $e'); // [Comment] If it fails, log the error but don't crash the app since this is a silent background task.
    }
  }

  // --- HELPER METHODS ---

  // [Comment] Helper function to check if the current user is a mobile field worker.
  bool _hasDistributorRole(Iterable<String> userRoles) {
    return userRoles.contains(RolesType.distributor.toValue()) ||
        userRoles.contains(RolesType.communityDistributor.toValue());
  }

  // [Comment] Helper function to check if a sender/receiver ID is just a generic label for a delivery truck, rather than a specific clinic.
  bool _isDeliveryTeamCode(String id) {
    final value = id.trim();
    return value == 'DELIVERY_TEAM' ||
        value == 'Delivery Team' ||
        value.startsWith('DELIVERY');
  }

  // [Comment] Helper function used during sync to compile a unique list of facility IDs that were involved in stock transfers.
  void _addStockFacilityCandidate(
    Set<String> ids,
    String? candidate,
    String receiverId,
  ) {
    final value = candidate?.trim();
    if (value == null || value.isEmpty) return; // [Comment] Skip empty values.
    if (value == receiverId) return; // [Comment] Skip if the facility is just the user themselves.
    if (_isDeliveryTeamCode(value)) return; // [Comment] Skip if it's a generic delivery team string.
    ids.add(value); // [Comment] Add the valid facility ID to the set.
  }

  /// Distributor/community-distributor stock is downloaded by receiver UUID.
  /// Persist the real facilities referenced by those stock rows so later
  /// usage-based facility/product filters can read Facility.usage locally.
  // [Comment] A specific helper function for mobile "Distributors" (workers walking door-to-door). 
  // [Comment] When they download their stock receipts, we also need to download the details of the Warehouses that sent them that stock.
  Future<void> _downsyncFacilitiesForDistributorReceivedStocks({
    required String projectId,
    required UserRequestModel userObject,
    required Iterable<String> userRoles,
    required List<StockModel> stockEntries,
  }) async {
    // [Comment] If the user isn't a distributor, or they have zero stock, skip this entirely.
    if (!_hasDistributorRole(userRoles) || stockEntries.isEmpty) return;

    final receiverId = userObject.uuid; // [Comment] The distributor's personal ID.
    final facilityIds = <String>{}; // [Comment] A 'Set' ensures we only keep unique facility IDs.

    // [Comment] Loop through every piece of stock the distributor received.
    for (final stock in stockEntries) {
      if (stock.receiverId != receiverId) continue;

      // [Comment] Look at the stock record. Who sent it? Add their ID to our list.
      _addStockFacilityCandidate(facilityIds, stock.senderId, receiverId);
      // [Comment] What facility was it dispatched from? Add that ID.
      _addStockFacilityCandidate(facilityIds, stock.facilityId, receiverId);
      // [Comment] Was a third party involved? Add their ID.
      _addStockFacilityCandidate(
        facilityIds,
        stock.transactingPartyId,
        receiverId,
      );
    }

    if (facilityIds.isEmpty) return; // [Comment] If no valid facilities were found, exit.

    try {
      // [Comment] Ask the server for the details of these specific facilities linked to this project.
      final projectFacilities = await projectFacilityRemoteRepository.search(
        ProjectFacilitySearchModel(
          projectId: [projectId],
          facilityId: facilityIds.toList(),
        ),
      );

      // [Comment] Save those links locally.
      if (projectFacilities.isNotEmpty) {
        await projectFacilityLocalRepository.bulkCreate(projectFacilities);
      }

      // [Comment] Compile the final list of IDs we actually need to fetch full details for.
      final facilityIdsToFetch = projectFacilities.isNotEmpty
          ? projectFacilities.map((pf) => pf.facilityId).toSet().toList()
          : facilityIds.toList();

      if (facilityIdsToFetch.isEmpty) return;

      // [Comment] Ask the server for the names, addresses, and capacities of those facilities.
      final facilities = await facilityRemoteRepository.search(
        FacilitySearchModel(id: facilityIdsToFetch),
      );

      // [Comment] Save the full facility profiles locally.
      if (facilities.isNotEmpty) {
        await facilityLocalRepository.bulkCreate(facilities);
      }
    } catch (e) {
      // [Comment] Silent fail. Print the error but don't crash the app.
      debugPrint('Silent stock facility downsync failed: $e');
    }
  }

  // [Comment] Fetches the server's pre-calculated "Stock Ledger" (how many items are currently in the warehouse).
  Future<void> downSyncStockBalances(String projectId) async {
    try {
      // [Comment] Determine WHO we are asking the balance for (a person or a building).
      final userObject = await localSecureStore.userRequestModel;
      final userRoles = userObject?.roles.map((e) => e.code) ?? [];
      final isDistributor =
          userRoles.contains(RolesType.distributor.toValue()) ||
              userRoles.contains(RolesType.communityDistributor.toValue());

      // [Comment] Get the facilities and medicines associated with this project.
      final projectFacilities = await projectFacilityLocalRepository.search(
        ProjectFacilitySearchModel(projectId: [projectId]),
      );

      final projectResources = await projectResourceLocalRepository.search(
        ProjectResourceSearchModel(projectId: [projectId]),
      );

      // [Comment] Filter down to the facilities the user actually works at right now.
      final currentFacilities = projectFacilities.where((pf) {
        final facilityLevel = pf.additionalFields?.fields
            .where((f) => f.key == 'facilityLevel')
            .firstOrNull
            ?.value;
        return facilityLevel == null || facilityLevel == 'current';
      }).toList();

      List<String> facilityIds;
      if (isDistributor) {
        // [Comment] Distributors check their own backpack balance.
        facilityIds = [userObject?.uuid ?? ''];
      } else {
        // [Comment] Managers check the warehouse balance.
        facilityIds = currentFacilities
            .map((e) => e.facilityId)
            .whereType<String>()
            .toSet()
            .toList();
      }

      // [Comment] Get the IDs of the specific items we need balances for (e.g., Bednets, Malaria Pills).
      final productVariantIds = projectResources
          .map((pr) => pr.resource.productVariantId)
          .whereType<String>()
          .toSet()
          .toList();

      if (facilityIds.isEmpty ||
          productVariantIds.isEmpty ||
          facilityIds.first.isEmpty) return;

      // Build balance keys for all facility × product variant combinations
      // [Comment] Create a unique ID for every combination. E.g., "Warehouse123_Paracetamol500mg"
      final balanceKeys = <String>[];
      for (final facilityId in facilityIds) {
        for (final productVariantId in productVariantIds) {
          balanceKeys.add(generateBalanceKey(facilityId, productVariantId));
        }
      }

      // Fetch from server
      // [Comment] Ask the server: "Give me the final balance for these specific warehouse + medicine combinations."
      final remoteBalances = await userActionRemoteRepository.search(
        UserActionSearchModel(
            clientReferenceId: balanceKeys, projectId: projectId),
      );

      if (remoteBalances.isEmpty) return; // [Comment] If the server has no balances, stop.

      // For each fetched balance, create or update locally
      for (final remoteBalance in remoteBalances) {
        // [Comment] Check if we already have an old balance saved locally for this combination.
        final existing = await userActionLocalRepository.search(
          UserActionSearchModel(
            clientReferenceId: [remoteBalance.clientReferenceId],
          ),
        );

        if (existing.isNotEmpty) {
          // [Comment] Update the old balance with the fresh numbers from the server.
          await userActionLocalRepository.update(
            remoteBalance,
            createOpLog: false, // Don't sync back up.
          );
        } else {
          // [Comment] Create a brand new balance record locally.
          await userActionLocalRepository.create(
            remoteBalance,
            createOpLog: false, // Don't sync back up.
          );
        }
      }
    } catch (e) {
      debugPrint('Stock balance downsync error: $e');
    }
  }

  /// Creates or updates UserAction balance records after stock downsync.
  /// This ensures that balance records exist for all facility × product variant combinations
  /// based on the locally available stock data.
  // [Comment] Note: This function appears to be an older or alternative way to calculate balances LOCALLY on the device, rather than fetching them pre-calculated from the server like the function above.
  Future<void> _createStockBalanceUserActions({
    required ProjectModel project,
    required List<String> receiverIds,
    required List<String> productVariantIds,
    required Iterable<String> userRoles,
    required UserRequestModel? userObject,
  }) async {
    try {
      // [Comment] Setup the context (Distributor vs Manager) just like the previous function.
      final isDistributor =
          userRoles.contains(RolesType.distributor.toValue()) ||
              userRoles.contains(RolesType.communityDistributor.toValue());

      final projectFacilities = await projectFacilityLocalRepository.search(
        ProjectFacilitySearchModel(projectId: [project.id]),
      );

      final currentFacilities = projectFacilities.where((pf) {
        final facilityLevel = pf.additionalFields?.fields
            .where((f) => f.key == 'facilityLevel')
            .firstOrNull
            ?.value;
        return facilityLevel == null || facilityLevel == 'current';
      }).toList();

      List<String> facilityIds;
      if (isDistributor) {
        facilityIds = [userObject?.uuid ?? ''];
      } else {
        facilityIds = currentFacilities
            .map((e) => e.facilityId)
            .whereType<String>()
            .toSet()
            .toList();
      }

      if (facilityIds.isEmpty || facilityIds.first.isEmpty) return;
      if (productVariantIds.isEmpty) return;

      // Calculate balance for each facility × product variant combination
      for (final facilityId in facilityIds) {
        for (final productVariantId in productVariantIds) {
          // Get all stocks for this facility and product
          // [Comment] Fetch every single "receipt" (stock coming in).
          final receivedStocks = await stockLocalRepository.search(
            StockSearchModel(receiverId: facilityId),
          );
          // [Comment] Fetch every single "dispatch" (stock going out).
          final sentStocks = await stockLocalRepository.search(
            StockSearchModel(senderId: facilityId),
          );

          // [Comment] Compile them all into one big list of transactions for this specific item.
          final allStocksMap = <String, StockModel>{};
          for (final stock in receivedStocks) {
            if (stock.productVariantId == productVariantId) {
              allStocksMap[stock.clientReferenceId] = stock;
            }
          }
          for (final stock in sentStocks) {
            if (stock.productVariantId == productVariantId) {
              allStocksMap[stock.clientReferenceId] = stock;
            }
          }
          final allStocks = allStocksMap.values.toList();

          // Calculate the balance
          // [Comment] Run a mathematical utility that adds all the 'In' stock and subtracts all the 'Out' stock.
          final metrics = StockCalculationUtils.calculateStockMetrics(
            stockList: allStocks,
            facilityId: facilityId,
            productId: productVariantId,
            isDistributor: isDistributor,
          );

          final balance = metrics['stockInHand'] ?? 0.0;
          final balanceKey = generateBalanceKey(facilityId, productVariantId);

          // Check if UserAction already exists
          // [Comment] Check if we've already created a ledger entry for this balance today.
          final existingActions = await userActionLocalRepository.search(
            UserActionSearchModel(clientReferenceId: [balanceKey]),
          );

          final now = DateTime.now().millisecondsSinceEpoch;
          final loggedInUserUuid = userObject?.uuid ?? '';

          // [Comment] Build the actual 'UserAction' record that acts as the official ledger entry for this balance.
          final balanceAction = UserActionModel(
            clientReferenceId: balanceKey,
            action: 'STOCK_BALANCE', // [Comment] Categorize this action clearly.
            projectId: project.id,
            boundaryCode: project.address?.boundary ?? "",
            latitude: 0.0,
            longitude: 0.0,
            locationAccuracy: 0.0,
            isSync: false,
            timestamp: now,
            id: existingActions.isNotEmpty ? existingActions.first.id : null,
            rowVersion: existingActions.isNotEmpty
                ? existingActions.first.rowVersion
                : null,
            tenantId: userObject?.tenantId ?? '',
            nonRecoverableError: false,
            additionalFields: UserActionAdditionalFields(
              version: 1,
              fields: [
                AdditionalField('balance', balance.toString()), // [Comment] Store the final calculated number.
                AdditionalField('facilityId', facilityId),
                AdditionalField('productVariantId', productVariantId),
              ],
            ),
            // [Comment] Attach audit logs so we know EXACTLY who calculated this balance and when.
            auditDetails: existingActions.isNotEmpty
                ? existingActions.first.auditDetails
                : AuditDetails(createdBy: loggedInUserUuid, createdTime: now),
            clientAuditDetails: existingActions.isNotEmpty
                ? existingActions.first.clientAuditDetails
                : ClientAuditDetails(
                    createdBy: loggedInUserUuid,
                    createdTime: now,
                    lastModifiedBy: loggedInUserUuid,
                    lastModifiedTime: now,
                  ),
          );

          /// INFO: need to revisit as user action is getting create and update to server also
          // [Comment] Save this ledger entry. Notice `createOpLog: true`. This means the tablet WILL sync this balance up to the central server later so headquarters can see it.
          if (existingActions.isNotEmpty) {
            await userActionLocalRepository.update(
              balanceAction,
              createOpLog: true,
            );
          } else {
            await userActionLocalRepository.create(
              balanceAction,
              createOpLog: true,
            );
          }

          debugPrint(
              'STOCK_BALANCE_INIT: Created/updated balance for $facilityId/$productVariantId = $balance');
        }
      }
    } catch (e) {
      debugPrint('STOCK_BALANCE_INIT: Error - $e');
    }
  }

  // [Comment] A helper function to save UI form blueprints (JSON schemas) directly to the device's SharedPreferences.
  Future<void> storeSchema(dynamic schemaJson) async {
    // [Comment] Initialize the SharedPreferences instance, which acts like a small, persistent dictionary on the phone.
    final prefs = await SharedPreferences.getInstance();
    const schemaKey = 'app_config_schemas';

    // Get the unique name and version from schema
    // [Comment] Extract the identifying name of the form (e.g., "HouseholdRegistrationForm").
    final schemaName = schemaJson['name'];

    // Load existing schemas
    // [Comment] Fetch all currently saved form blueprints from the phone's memory.
    final existingSchemasRaw = prefs.getString(schemaKey);
    // [Comment] Decode them from a raw String back into a usable Dart Map (dictionary).
    final Map<String, dynamic> existingSchemas =
        existingSchemasRaw != null ? json.decode(existingSchemasRaw) : {};

    // [Comment] Wrap the new form blueprint in a 'data' object.
    final updatedEntry = {
      'data': schemaJson,
    };

    // Update the map
    // [Comment] Add the new form blueprint to our dictionary (or overwrite the old one if it shares the same name).
    existingSchemas[schemaName] = updatedEntry;

    // Save updated schemas
    // [Comment] Convert the entire dictionary back into a text string and save it to the phone.
    await prefs.setString(schemaKey, json.encode(existingSchemas));
  }

  // [Comment] This function is crucial for Dynamic UI. It takes raw form layouts and injects the actual dropdown options (Enums) into them before saving.
  Future<void> enrichFormSchemasWithEnumsForForms(
    dynamic formConfigs,
  ) async {
    // Filter only FORM type screens
    // [Comment] Look through the app's configuration and isolate only the screens that require user input (Forms).
    final formTypeConfigs = formConfigs['flows']
        .where((config) => config['screenType'] == 'FORM')
        .toList();

    // Nothing to enrich
    // [Comment] If there are no forms, just save the raw config and exit.
    if (formTypeConfigs.isEmpty) {
      await storeSchema(formConfigs);
      return;
    }

    // Collect all module.master pairs across all form pages
    // [Comment] Create an empty map to keep track of exactly what dropdown data we need to ask the server for.
    final Map<String, Set<String>> moduleToMasters = {};

    // [Comment] Deeply nest into the JSON layout: Flows -> Pages -> Properties (the actual input fields).
    for (final formConfig in formTypeConfigs) {
      final pages = formConfig['pages'] ?? [];
      for (final page in pages) {
        final properties = page['properties'] ?? [];
        for (final property in properties) {
          // [Comment] Look for 'schemaCode'. This is a pointer telling the app: "This field needs a list of values from the server."
          final schemaCode = property['schemaCode'];
          if (schemaCode != null && schemaCode.toString().isNotEmpty) {
            // [Comment] The code is usually formatted as "moduleName.masterName" (e.g., "common-masters.GenderType").
            final parts = schemaCode.split('.');
            if (parts.length == 2) {
              final module = parts[0];
              final master = parts[1];
              // [Comment] Add this requirement to our map so we can fetch it later.
              moduleToMasters.putIfAbsent(module, () => <String>{}).add(master);
            }
          }
        }
      }
    }

    // ✅ If no schemaCode found, just store as-is
    // [Comment] If none of the form fields require server-provided dropdowns, just save the form and exit.
    if (moduleToMasters.isEmpty) {
      await storeSchema(formConfigs);
      return;
    }

    // Prepare module details for MDMS request
    // [Comment] Format our gathered requirements into the exact data structure the MDMS API expects.
    final moduleDetails = moduleToMasters.entries.map((entry) {
      return MdmsModuleDetailModel(
        moduleName: entry.key,
        masterDetails:
            entry.value.map((m) => MdmsMasterDetailModel(m)).toList(),
      );
    }).toList();

    // Fetch all master data in a single MDMS call
    // [Comment] Ask the central server for all the dropdown lists we need in one single network request to save time.
    final mdmsResponse = await mdmsRepository.searchMDMS(
      envConfig.variables.mdmsApiPath,
      MdmsRequestModel(
        mdmsCriteria: MdmsCriteriaModel(
          tenantId: envConfig.variables.tenantId,
          moduleDetails: moduleDetails,
        ),
      ).toJson(),
    );

    // ✅ Now enrich all FORM screens with enums
    // [Comment] Now that we have the data from the server, we need to inject it back into the form blueprints.
    for (final formConfig in formTypeConfigs) {
      final pages = formConfig['pages'] ?? [];
      for (final page in pages) {
        final properties = page['properties'] ?? [];
        for (final property in properties) {
          final schemaCode = property['schemaCode'];
          if (schemaCode != null && schemaCode.toString().isNotEmpty) {
            final parts = schemaCode.split('.');
            if (parts.length == 2) {
              final module = parts[0];
              final master = parts[1];
              // [Comment] Look up the specific dropdown options we got from the server.
              final enumValues = mdmsResponse[module]?[master];

              if (enumValues != null) {
                // [Comment] Inject the options directly into the property's 'enums' list.
                // [Comment] Now, when the UI renders this form offline, the dropdown menu will already be fully populated.
                property['enums'] = enumValues
                    .map((e) => {
                          'code': e['code'],
                          'name': e['name'] ?? e['code'],
                        })
                    .toList();
              }
            }
          }
        }
      }
    }

    // ✅ Finally, store the full formConfigs (including updated FORM ones)
    // [Comment] Save the fully enriched, offline-ready form blueprints to the phone.
    await storeSchema(formConfigs);
  }

  // [Comment] A small utility to figure out the primary type of a project, with a specific fallback rule for "SMC_ITN" (a combined health campaign type).
  static ProjectTypeModel? _getResolvedProjectType(ProjectModel project) {
    final primaryType = project.additionalDetails?.projectType;
    final additionalType = project.additionalDetails?.additionalProjectType;

    final isCombinedSmcItn = primaryType?.type == null ||
        primaryType?.type == 'SMC_ITN' ||
        additionalType?.type == 'SMC_ITN';

    return isCombinedSmcItn ? primaryType : additionalType;
  }

  // [Comment] Helper to extract just the ID string from the resolved project type.
  static String? resolveProjectTypeId(ProjectModel project) {
    final resolvedType = _getResolvedProjectType(project);
    return resolvedType?.id ?? project.projectTypeId;
  }

  // [Comment] Calculates how many records the app should try to download at once.
  FutureOr<int> _getBatchSize() async {
    try {
      final configs = await isar.appConfigurations.where().findAll();

      // [Comment] Pings a server to calculate the exact current internet speed in real-time.
      final double speed = await bandwidthCheckRepository.pingBandwidthCheck(
        bandWidthCheckModel: null,
      );

      // [Comment] Passes the measured speed into a utility function that returns a safe batch size (e.g., 20 for slow 3G, 100 for fast WiFi).
      int configuredBatchSize = getBatchSizeToBandwidth(
        speed,
        configs,
        isDownSync: true,
      );
      return configuredBatchSize;
    } catch (e) {
      rethrow;
    }
  }

  // [Comment] Security and Auditing function: If a user logs into a different tablet, the system needs a record of it.
  Future<void> _createUserActionForDeviceSwitch(ProjectModel project) async {
    // [Comment] Read the recorded reason for switching and the old device's ID token.
    final deviceSwitchReason = await localSecureStore.deviceSwitchReason;
    final existingDeviceToken = await localSecureStore.existingDeviceToken;
    try {
      if (deviceSwitchReason != null && existingDeviceToken != null) {
        // [Comment] Get the push notification token for the *new* tablet they are currently holding.
        final currentToken = context.currentRegisteredToken;
        if (currentToken != null) {
          // [Comment] Update local secure storage to recognize this new tablet as their primary device.
          await localSecureStore.setUserDeviceToken(currentToken);
        }

        // [Comment] Construct an official Audit Record (UserAction) detailing the device switch.
        UserActionModel userActionModel = UserActionModel(
            latitude: 0,
            longitude: 0,
            locationAccuracy: 0,
            clientReferenceId: IdGen.i.identifier,
            projectId: project.id,
            action: Constants.other,
            beneficiaryTag: Constants.deviceSwitch,
            tenantId: envConfig.variables.tenantId,
            boundaryCode: project.address?.boundary ?? Constants.deviceSwitch,
            // [Comment] Stamp exactly who did this and when.
            auditDetails: AuditDetails(
              createdBy: context.loggedInUserUuid,
              createdTime: DateTime.now().millisecondsSinceEpoch,
              lastModifiedBy: context.loggedInUserUuid,
              lastModifiedTime: DateTime.now().millisecondsSinceEpoch,
            ),
            clientAuditDetails: ClientAuditDetails(
              createdBy: context.loggedInUserUuid,
              createdTime: DateTime.now().millisecondsSinceEpoch,
              lastModifiedBy: context.loggedInUserUuid,
              lastModifiedTime: DateTime.now().millisecondsSinceEpoch,
            ),
            // [Comment] Attach the specific evidence: "Why they switched", "Old Tablet ID", and "New Tablet ID".
            additionalFields: UserActionAdditionalFields(version: 1, fields: [
              AdditionalField(Constants.deviceSwitchReason, deviceSwitchReason),
              AdditionalField(Constants.oldDeviceToken, existingDeviceToken),
              if (currentToken != null)
                AdditionalField(Constants.newDeviceToken, currentToken),
            ]));

        // [Comment] Find the correct API URL to send this audit log to.
        final serviceRegistry = await isar.serviceRegistrys.where().findAll();
        final apiEndPoint = Constants.getMultiLoginEndPoint(
          serviceRegistry: serviceRegistry,
          service: Constants.userActionService,
          action: ApiOperation.bulkCreate.toValue(),
          entityName: Constants.userActionEntity,
        );

        // [Comment] Dispatch an event to the Authentication BLoC to actually upload this audit record to the server.
        context.read<AuthBloc>().add(
              AuthEvent.switchDeviceUserAction(
                  userActionModel: userActionModel, apiEndPoint: apiEndPoint),
            );
      }
    } catch (error) {
      rethrow;
    }
  }
}

@freezed
class ProjectEvent with _$ProjectEvent {
  const factory ProjectEvent.initialize() = ProjectInitializeEvent;

  const factory ProjectEvent.selectProject(ProjectModel model) =
      ProjectSelectProjectEvent;
}

@freezed
class ProjectState with _$ProjectState {
  const ProjectState._();

  const factory ProjectState({
    @Default([]) List<ProjectModel> projects,
    ProjectType? projectType,
    ProjectCycle? selectedCycle,
    ProjectModel? selectedProject,
    @Default(false) bool loading,
    ProjectSyncErrorType? syncError,
  }) = _ProjectState;

  bool get isEmpty => projects.isEmpty;

  bool get isNotEmpty => !isEmpty;

  bool get hasSelectedProject => selectedProject != null;
}

enum ProjectSyncErrorType {
  projectStaff,
  project,
  projectFacilities,
  facilities,
  productVariants,
  serviceDefinitions,
  boundary,
  appConfig,
  attendance,
  userAction,
  stockDownsync
}
