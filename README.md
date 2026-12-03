# Workshop 5 - Offline-First Waiting Room

A Flutter waiting-room application built with an offline-first architecture.

Clients are always written to a local SQLite database first, so the queue keeps
working without Internet access. When Supabase is configured, unsynced clients
are uploaded in the background and remote realtime changes are merged back into
the local queue.

## Features

- SQLite queue persisted in `waiting_room.db`.
- Offline-first writes: local insert happens before any network call.
- Background synchronization with per-record failure isolation, automatic
  retry while clients are pending, and a manual "Sync now" action.
- Supabase Realtime subscription for remote updates, persisted locally without
  duplicate rows or sync loops.
- Geolocation with permission handling, low accuracy and a 10 second timeout.
- Lat/Lng shown to four decimal places, or "Location not captured".
- Add and remove clients with loading, error and empty states.
- Queue counter and sync/offline status indicators.

## Project structure

```
lib/
  config/supabase_config.dart
  geolocation_service.dart
  main.dart
  models/client.dart
  providers/queue_provider.dart
  screens/waiting_room_screen.dart
  services/local_queue_service.dart
  services/remote_client_repository.dart
  services/supabase_client_repository.dart
test/
  geolocation_service_test.dart
  local_queue_service_test.dart
  queue_provider_geolocation_test.dart
  supabase_config_test.dart
  widget_test.dart
  mocks.dart
```

## Supabase configuration

No credentials are committed to the repository. Pass them with `--dart-define`:

```sh
flutter run \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-publishable-key
```

Use only the Supabase **publishable/anon** key in the Flutter client. Keys that
start with `sb_secret_`, or JWTs whose payload declares the `service_role`, are
rejected. If either value is empty or the key is privileged, the app starts in
offline-only mode. Supabase is never initialized in that mode, so the app runs
without any backend. Credentials are never printed or committed.

Create the remote table from `supabase/schema.sql` in the Supabase SQL editor.
For this classroom demo, Realtime must be enabled for the `clients` table.

The remote table is expected to contain:

| column     | type             |
| ---------- | ---------------- |
| id         | text primary key |
| name       | text not null    |
| lat        | double precision |
| lng        | double precision |
| created_at | text not null    |

The local-only `is_synced` column is removed before the upsert payload is sent.

## Platform setup

Android (`android/app/src/main/AndroidManifest.xml`) declares `INTERNET`,
`ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`.

iOS (`ios/Runner/Info.plist`) declares `NSLocationWhenInUseUsageDescription`.

## Run

```sh
flutter pub get
dart run build_runner build
flutter run
```

To run with Supabase:

```sh
flutter run \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-publishable-key
```

When configured, pending clients are retried automatically every 15 seconds and
whenever a client is added or the sync button is pressed. Realtime remote inserts
are written to SQLite as already synced, so they are not uploaded again.

## Test

```sh
dart run build_runner build
flutter test
```

Tests use an isolated in-memory SQLite database (`sqflite_common_ffi`) and a
mocked `GeolocationService`, so they do not need a device, GPS hardware or a
Supabase connection.

## Static analysis

```sh
flutter analyze
```
