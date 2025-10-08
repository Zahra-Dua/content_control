# Features Structure

This directory contains the main features of the Content Control app, organized using Clean Architecture principles.

## URL Tracking Feature (`url_tracking/`)

### Structure:
- **`data/`** - Data layer
  - `datasources/` - External data sources (services, APIs)
  - `models/` - Data models (VisitedUrl, BrowserInfo)
  - `repositories/` - Repository implementations
- **`domain/`** - Business logic layer
  - `entities/` - Business entities (VisitedUrlEntity, BrowserInfoEntity)
  - `repositories/` - Repository interfaces
  - `usecases/` - Business use cases (GetVisitedUrls, AddVisitedUrl, etc.)
- **`presentation/`** - UI layer
  - `bloc/` - BLoC state management (events, states, bloc)
  - `pages/` - Screen widgets
  - `widgets/` - Reusable UI components

### Key Components:
- **Entities**: Pure business objects without dependencies
- **Use Cases**: Encapsulate business logic and orchestrate data flow
- **Repository Interface**: Defines data access contract
- **Repository Implementation**: Concrete implementation using data sources
- **BLoC**: Manages UI state and handles user interactions

## App Limits Feature (`app_limits/`)

### Structure:
- **`data/`** - Data layer
  - `datasources/` - External data sources (UsageStatsService, LocalStorageService)
  - `models/` - Data models (AppUsageStats)
  - `repositories/` - Repository implementations
- **`domain/`** - Business logic layer
  - `entities/` - Business entities (AppUsageEntity, AppLimitEntity, GlobalLimitEntity)
  - `repositories/` - Repository interfaces
  - `usecases/` - Business use cases (GetAppUsageStats, SetAppLimit, etc.)
- **`presentation/`** - UI layer
  - `bloc/` - BLoC state management (events, states, bloc)
  - `pages/` - Screen widgets (DigitalWellbeingScreen)
  - `widgets/` - Reusable UI components

### Key Components:
- **Entities**: Business objects for app usage, limits, and restrictions
- **Use Cases**: Handle app limit management and global screen time limits
- **Repository Interface**: Defines app limits data access contract
- **Repository Implementation**: Concrete implementation using native services
- **BLoC**: Manages app limits UI state and user interactions

## Benefits of This Structure:

1. **Separation of Concerns**: Each layer has a specific responsibility
2. **Testability**: Business logic is isolated and easily testable
3. **Maintainability**: Changes in one layer don't affect others
4. **Scalability**: Easy to add new features following the same pattern
5. **Dependency Inversion**: High-level modules don't depend on low-level modules
6. **Single Responsibility**: Each class has one reason to change

## Usage:

Each feature is self-contained and can be developed, tested, and maintained independently. The features communicate through well-defined interfaces and use dependency injection for loose coupling.
