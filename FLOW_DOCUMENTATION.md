# Health Campaign Field Worker App - Complete Flow Documentation

## Table of Contents
1. [App Startup Flow](#app-startup-flow)
2. [Project Selection Flow](#project-selection-flow)
3. [Boundary Selection Flow](#boundary-selection-flow)
4. [Role-Based Behavior](#role-based-behavior)
5. [Data Synchronization](#data-synchronization)

---

## App Startup Flow

### Overview
When the app starts, it follows these steps to load all necessary data:

```
App Start
   ↓
ProjectBloc._handleProjectInit() 
   ↓
Check Device Connectivity (Online/Offline?)
   ↓
   ├─ ONLINE + Project Setup NOT Complete → _loadOnline()
   │     ↓
   │     Fetch ProjectStaff (user assignments)
   │     ↓
   │     For each ProjectStaff → Fetch Project details
   │     ↓
   │     Download: Facilities, Product Variants, Service Definitions
   │     ↓
   │     Store everything locally
   │     ↓
   │     IF ONLY 1 PROJECT → Auto-select it
   │
   └─ OFFLINE or Already Set Up → _loadOffline()
         ↓
         Load Projects from Local Database
         ↓
         Load Boundaries from Local Cache
```

### Step-by-Step Details

#### Step 1: Check Internet Connection
- Uses `Connectivity` package to detect WiFi or Mobile data
- Determines if device should fetch fresh data from server

#### Step 2a: ONLINE MODE (_loadOnline)
**When**: Device has internet AND project data not yet downloaded

Process:
1. **Calculate Batch Size**: Check device bandwidth to determine how many records to download at once
2. **Get Current User**: Retrieve logged-in user's UUID from secure storage
3. **Fetch ProjectStaff**: Search server for all projects assigned to this user
   - ProjectStaff is a junction table linking users to projects
4. **Fetch Projects**: For each ProjectStaff record, get the actual Project details
5. **Download Related Data**:
   - **Facilities**: Health centers, clinics, etc.
   - **Product Variants**: Medicines, supplies, vaccines
   - **Service Definitions**: What services each project offers
   - **Project Types**: Classification and cycles for projects
6. **Store Locally**: All data saved to local Isar database for offline use

#### Step 2b: OFFLINE MODE (_loadOffline)
**When**: Device is offline OR project setup already complete

Process:
1. **Query Local Database**: Retrieve all projects from Isar for current tenant
2. **Load Boundaries**: Fetch all boundaries from local cache
3. **Restore State**: Populate BoundaryBloc singleton with cached boundaries

### Example Scenarios

**Scenario 1: First Time App Launch (Online)**
```
User opens app for first time
↓
No internet: Shows cached empty state (No projects)
↓
Has internet: 
  - Finds 2 projects assigned to user
  - Downloads all related data
  - Shows project selection screen
```

**Scenario 2: Single Project Assigned**
```
User opens app
↓
Finds 1 project assigned
↓
If online and fresh data needed:
  - Auto-downloads all data
  - Auto-selects project
  - Proceeds to boundary selection
↓
If offline:
  - Loads from local storage
  - Auto-selects project
  - Proceeds to boundary selection
```

---

## Project Selection Flow

### Overview
After initialization, if multiple projects exist, user sees a project list.
If only one project exists, it's auto-selected and flow continues to boundary selection.

```
Project Selection
   ↓
User Sees Project List (if > 1 project)
   ↓
User Taps "Select" on a project
   ↓
ProjectBloc._handleProjectSelection() triggered
   ↓
├─ Load Attendance Registers (if user is Supervisor/Distributor)
├─ Fetch Boundaries for project
├─ Check row versions (to see if boundary data needs refresh)
├─ Load Project Facilities (health centers at different levels)
├─ Trigger Silent Stock Download
└─ Emit successful state
   ↓
Navigate to Boundary Selection
```

### Important Behaviors During Project Selection

#### 1. Role-Based Data Loading

**District Supervisor / Team Supervisor**:
- Loads Attendance Registers using their staffId
- Fetches all team members assigned to them
- Loads Attendance Logs for performance tracking

**Distributor**:
- Loads Attendance Registers using attendeeId (tagged attendees)
- Gets non-mobile team members information

**Health Facility Worker**:
- Skips attendance register loading
- Proceeds directly to boundary selection

#### 2. Boundary Fetching
- Queries all boundaries associated with the selected project
- Used for hierarchical boundary selection later

#### 3. Row Version Check
- Compares local data version with server version
- If versions differ → fetches updated boundary data
- If versions match → uses cached data

#### 4. Project Facilities Loading
- Fetches all facilities assigned to this project
- Filters by boundary type based on project's assigned boundary
- Includes 2 levels up and 2 levels down from project boundary

**Example**:
- Project at Block level
- Fetches: State, District, Block, Ward (up/down 2 levels)
- Uses additional fields to identify "current" level facilities

#### 5. Push Notification Registration
- Registers current level facility IDs with notification service
- Allows receiving messages about assigned facilities

#### 6. Silent Stock Download
- Runs in background without blocking UI
- Downloads dispatched stock from server
- Stores locally for offline access
- Amount depends on user role

---

## Boundary Selection Flow

### Overview
Users select geographic boundaries (administrative divisions) to specify their work area.
This determines which beneficiaries they can access.

```
Boundary Selection Page Loads
   ↓
Initialize Form with Boundary Hierarchy
   ↓
Display Dropdowns for Each Level
   ↓
User Selects Boundaries Level-by-Level
   ↓
When user selects a level:
   └─ resetChildDropdowns() clears all deeper levels
   └─ Next level dropdown shows filtered options
   ↓
User Clicks Submit
   ↓
Validate Selections (based on role)
   ↓
Trigger Beneficiary Download
   ↓
Show Download Progress
   ↓
On Success → Navigate to Team Selection or Home
```

### Boundary Hierarchy Structure

Boundaries form a tree structure with multiple levels:

```
State (Level 0)
├── District (Level 1)
│   ├── Block (Level 2)
│   │   ├── Ward (Level 3 - DEEPEST LEVEL)
```

**Why Multi-Select at Deepest Level?**
- Users often need to cover multiple wards/villages
- Allows downloading beneficiary data for multiple areas at once
- Other levels use single-select because parent determines child data

### Single Select vs Multi-Select

```
State:       Single Select ✓
District:    Single Select ✓
Block:       Single Select ✓
Ward:        Multi-Select (allows selecting multiple) ✓
```

### Boundary Selection Workflow

**Step 1: User Selects State "Kwara"**
```
- FormControl['state'] = Kwara
- All other levels cleared
- BoundaryBloc triggered to fetch districts in Kwara
```

**Step 2: Dropdown Shows Filtered Districts**
```
Only districts in Kwara displayed:
- Ilorin
- Ilorin-East
- Kwara
- Offa
- Oyun
- Pategi
```

**Step 3: User Selects District "Ilorin"**
```
- FormControl['district'] = Ilorin
- Block level cleared
- Ward level cleared
- BoundaryBloc triggered to fetch blocks in Ilorin
```

**Step 4: User Selects Block "Ilorin-East"**
```
- FormControl['block'] = Ilorin-East
- Ward level cleared (but can multi-select multiple wards)
- BoundaryBloc triggered to fetch wards in Ilorin-East
```

**Step 5: User Selects Multiple Wards**
```
- FormControl['ward'] = [Ward A, Ward B, Ward C]
- Can keep adding/removing wards
- User clicks Submit when done
```

### Form Validation Rules

**For DISTRIBUTORS** (Required to select):
- ✅ State: REQUIRED
- ✅ District: REQUIRED
- ✅ Block: REQUIRED
- ✅ Ward: REQUIRED (at least one)

**For HEALTH FACILITY WORKERS**:
- ✅ State: REQUIRED (indicates work state)
- ⚠️ Other levels: OPTIONAL
- Allows flexibility for facility-based workers

**For OTHER ROLES**:
- ⚠️ All levels: OPTIONAL

### Download Process After Boundary Selection

When user taps "Submit":

```
Validate Boundaries
   ↓
Get Batch Size (based on bandwidth)
   ↓
Check if data already downloaded
   ↓
Count Records on Server
   ↓
IF Count > 0:
   ├─ Show "Data Found" dialog
   ├─ User confirms download
   └─ Beneficiary DownSync starts
ELSE:
   └─ Show "No Data Found"
   ↓
Download Progress Dialog Shows:
   - Current boundary being downloaded
   - Records synced / Total records
   - Progress bar
   ↓
If Download Success:
   ├─ If Distributor → Navigate to Team Selection
   └─ If Health Facility Worker → Navigate to Home
   ↓
If Download Failed:
   ├─ Show error dialog
   ├─ Option to retry or proceed without data
   └─ User decision determines next navigation
```

---

## Role-Based Behavior

### Distributor
**What they do**: Manage stock distribution to health facilities

**Boundary Selection**:
- ✅ REQUIRED to select boundaries
- Typically selects state + district + block + multiple wards
- Can span large geographic areas

**After Boundary Selection**:
- Downloads beneficiary data for all selected boundaries
- Proceeds to Team Selection (to choose team members)
- Accesses stock-related features

**Special Behaviors**:
- Can have non-mobile team members
- Receives stock notifications
- Downloads stock data silently after project selection

### Health Facility Worker
**What they do**: Provide health services at a specific facility

**Boundary Selection**:
- ✅ Optional (only State is required for context)
- Typically selects just their facility's location
- May work at one ward/village level

**After Boundary Selection**:
- Downloads beneficiary data for their area
- Proceeds directly to Home/Dashboard
- Access limited to their facility boundary

**Special Behaviors**:
- Restricted to their assigned facility
- Cannot access team management
- May not need multi-boundary selection

### District/Team Supervisor
**What they do**: Supervise teams and field workers

**Boundary Selection**:
- ✅ Can be required or optional based on configuration
- Selects supervisory boundaries (e.g., entire district)
- Accesses team performance data

**Attendance Data Loading**:
- Loads attendance registers for supervised staff
- Fetches attendance logs for tracking

---

## Data Synchronization

### Sync Types

#### 1. **Project Initialization Sync** (Online Mode)
- Downloads all base project data
- Runs when app first opens with internet
- Includes: Projects, Facilities, Service Definitions, Product Variants

#### 2. **Boundary Sync** (Project Selection)
- Fetches/refreshes boundary data for selected project
- Compares local vs server versions
- Updates if versions differ

#### 3. **Beneficiary Sync** (Boundary Selection)
- Downloads beneficiary records for selected boundaries
- Progress shown in dialog
- Batch downloading based on bandwidth

#### 4. **Stock Sync** (Silent Background)
- Runs after project selection without UI
- Downloads dispatched stock records
- Amount varies by role

#### 5. **Attendance Sync** (Project Selection)
- For supervisors: attendance registers and logs
- For distributors: team member attendance records

### Batch Downloading Strategy

Instead of downloading all records at once:
- Determines optimal batch size based on device bandwidth
- Downloads in chunks (e.g., 50 records per batch)
- Shows progress updates
- Allows cancellation
- Can resume if interrupted

### Offline Strategy

**If Offline During Sync**:
- Shows "Check Internet Connection" message
- Allows "Proceed Without Downloading"
- User can access previously downloaded data
- Will sync when internet is restored

**Switching Between Online/Offline**:
- App detects connectivity changes
- Automatically switches data source
- No manual refresh needed

---

## Key Data Models

### BoundaryModel
```dart
{
  id: "boundary_123",
  code: "KW",          // State code
  name: "Kwara",       // Display name
  boundaryType: "state",
  parent: null,
  children: [...]      // Child boundaries
}
```

### ProjectModel
```dart
{
  id: "project_1",
  name: "Health Campaign 2024",
  projectType: "SMC_ITN",
  address: {
    boundary: "KW",    // Assigned to Kwara state
    boundaryType: "state"
  }
}
```

### ProjectStaffModel
```dart
{
  id: "staff_1",
  staffId: "user_123",           // User ID
  projectId: "project_1",        // Project they're assigned to
  role: "distributor"
}
```

---

## Common Issues and Solutions

### Issue: "No Projects Found"
**Cause**: User has no ProjectStaff assignments
**Solution**: Check server for ProjectStaff records for this user

### Issue: Auto-Selection Not Working
**Cause**: Project setup not complete, even with 1 project
**Solution**: Check if all related data (facilities, boundaries) downloaded successfully

### Issue: Boundary Dropdown Empty
**Cause**: BoundaryBloc state not updated after parent selection
**Solution**: Verify resetChildDropdowns() is called with correct parent label

### Issue: Download Stuck at 0%
**Cause**: Batch size too large for slow connection
**Solution**: App auto-detects bandwidth; check network speed

### Issue: "Insufficient Storage"
**Cause**: Device storage too low for download
**Solution**: Free up device storage or increase batch size to download less at once

---

## Navigation Flow Summary

```
App Start
   ↓
[ProjectBloc Init]
   ↓
Project List Screen (if > 1 project)
   ↓
[ProjectBloc Select] ← Auto-select if 1 project
   ↓
Boundary Selection Screen
   ↓
[BeneficiaryDownSync]
   ↓
IF Distributor: Team Selection Screen
IF Other Roles: Home/Dashboard Screen
```

