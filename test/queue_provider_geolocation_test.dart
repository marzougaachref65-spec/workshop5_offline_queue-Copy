import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mockito/mockito.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workshop5_offline_queue/models/client.dart';
import 'package:workshop5_offline_queue/providers/queue_provider.dart';
import 'package:workshop5_offline_queue/services/local_queue_service.dart';
import 'package:workshop5_offline_queue/services/remote_client_repository.dart';

import 'mocks.mocks.dart';

class _FakeRemoteRepository implements RemoteClientRepository {
  _FakeRemoteRepository({this.failingIds = const {}, this.stream});

  final Set<String> failingIds;
  final Stream<List<Client>>? stream;
  final List<Client> upserted = [];
  final List<String> deleted = [];

  @override
  Future<void> upsertClient(Client client) async {
    if (failingIds.contains(client.id)) {
      throw Exception('Network unavailable');
    }
    upserted.add(client);
  }

  @override
  Future<void> deleteClient(String id) async {
    deleted.add(id);
  }

  @override
  Stream<List<Client>> watchClients() => stream ?? const Stream.empty();
}

class _FlakyRemoteRepository implements RemoteClientRepository {
  static const int _failuresBeforeSuccess = 1;

  int attempts = 0;
  final List<Client> upserted = [];

  @override
  Future<void> upsertClient(Client client) async {
    attempts++;
    if (attempts <= _failuresBeforeSuccess) {
      throw Exception('Network unavailable');
    }
    upserted.add(client);
  }

  @override
  Future<void> deleteClient(String id) async {}

  @override
  Stream<List<Client>> watchClients() => const Stream.empty();
}

class _CancelTrackingRemoteRepository implements RemoteClientRepository {
  final StreamController<List<Client>> controller =
      StreamController<List<Client>>.broadcast();
  bool cancelled = false;

  @override
  Future<void> upsertClient(Client client) async {}

  @override
  Future<void> deleteClient(String id) async {}

  @override
  Stream<List<Client>> watchClients() {
    return controller.stream.asBroadcastStream(
      onCancel: (_) {
        cancelled = true;
      },
    );
  }
}

Future<void> waitUntil(FutureOr<bool> Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late LocalQueueService localService;
  late DatabaseFactory factory;
  late MockGeolocationService geolocationService;

  setUp(() async {
    factory = createDatabaseFactoryFfi();
    localService = await LocalQueueService.open(
      databaseFactory: factory,
      inMemory: true,
    );
    geolocationService = MockGeolocationService();
  });

  tearDown(() async {
    await localService.close();
  });

  Position buildPosition({
    double latitude = 37.7749,
    double longitude = -122.4194,
  }) {
    return Position(
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime.utc(2026, 1, 1, 12),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  Client buildClient({
    String id = 'client-1',
    String name = 'Alice',
    double? lat,
    double? lng,
  }) {
    return Client(
      id: id,
      name: name,
      lat: lat,
      lng: lng,
      createdAt: DateTime.utc(2026, 1, 1, 12),
    );
  }

  test('loads local clients immediately without a remote connection', () async {
    await localService.insertClientLocally(buildClient());
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
    );

    await provider.initialize();

    expect(provider.isOfflineMode, isTrue);
    expect(provider.clients, hasLength(1));
    expect(provider.clients.single.name, 'Alice');
    expect(provider.isLoading, isFalse);

    provider.dispose();
  });

  test('stores mocked geolocation coordinates locally', () async {
    when(geolocationService.getCurrentPosition())
        .thenAnswer((_) async => buildPosition());
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      idGenerator: () => 'client-1',
      clock: () => DateTime.utc(2026, 1, 1, 12),
    );

    await provider.addClient('Alice');

    final stored = await localService.getClients();

    expect(provider.clients.single.lat, 37.7749);
    expect(provider.clients.single.lng, -122.4194);
    expect(provider.clients.single.hasLocation, isTrue);
    expect(stored.single.lat, 37.7749);
    expect(stored.single.lng, -122.4194);

    provider.dispose();
  });

  test('handles missing location without fake coordinates', () async {
    when(geolocationService.getCurrentPosition()).thenAnswer((_) async => null);
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      idGenerator: () => 'client-2',
    );

    await provider.addClient('Bob');

    final stored = await localService.getClients();

    expect(provider.clients.single.lat, isNull);
    expect(provider.clients.single.lng, isNull);
    expect(provider.clients.single.hasLocation, isFalse);
    expect(stored.single.lat, isNull);
    expect(stored.single.lng, isNull);

    provider.dispose();
  });

  test('marks clients as synced after a successful upload', () async {
    when(geolocationService.getCurrentPosition())
        .thenAnswer((_) async => buildPosition());
    final remote = _FakeRemoteRepository();
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      remoteRepository: remote,
      idGenerator: () => 'client-1',
    );

    await provider.addClient('Alice');
    await provider.syncCompletion;

    final stored = await localService.getClients();

    expect(remote.upserted, hasLength(1));
    expect(remote.upserted.single.id, 'client-1');
    expect(
      remote.upserted.single.toRemoteMap().containsKey('is_synced'),
      isFalse,
    );
    expect(stored.single.isSynced, isTrue);
    expect(provider.pendingCount, 0);

    provider.dispose();
  });

  test('keeps local records when synchronization fails', () async {
    when(geolocationService.getCurrentPosition()).thenAnswer((_) async => null);
    final remote = _FakeRemoteRepository(failingIds: {'client-1'});
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      remoteRepository: remote,
      idGenerator: () => 'client-1',
    );

    await provider.addClient('Alice');
    await provider.syncCompletion;

    final stored = await localService.getClients();
    final unsynced = await localService.getUnsyncedClients();

    expect(stored, hasLength(1));
    expect(unsynced, hasLength(1));
    expect(stored.single.isSynced, isFalse);
    expect(provider.clients, hasLength(1));
    expect(provider.errorMessage, isNotNull);

    provider.dispose();
  });

  test('one failed record does not block the remaining records', () async {
    await localService.insertClientLocally(buildClient(id: 'failing'));
    await localService.insertClientLocally(
      buildClient(id: 'working', name: 'Bob'),
    );
    final remote = _FakeRemoteRepository(failingIds: {'failing'});
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      remoteRepository: remote,
    );

    await provider.syncUnsyncedClients();

    final stored = await localService.getClients();
    final synced = {for (final client in stored) client.id: client.isSynced};

    expect(remote.upserted.map((client) => client.id), ['working']);
    expect(synced['failing'], isFalse);
    expect(synced['working'], isTrue);

    provider.dispose();
  });

  test('retries pending clients on a later synchronization attempt', () async {
    await localService.insertClientLocally(buildClient(id: 'retry'));
    final remote = _FlakyRemoteRepository();
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      remoteRepository: remote,
    );

    await provider.syncUnsyncedClients();
    expect(await localService.getUnsyncedClients(), hasLength(1));

    await provider.syncUnsyncedClients();
    final stored = await localService.getClients();

    expect(stored.single.isSynced, isTrue);
    expect(remote.upserted, hasLength(1));
    expect(remote.attempts, 2);

    provider.dispose();
  });

  test(
    'automatically retries pending clients while remote is enabled',
    () async {
      await localService.insertClientLocally(buildClient(id: 'auto-retry'));
      final remote = _FlakyRemoteRepository();
      final provider = QueueProvider(
        localService: localService,
        geolocationService: geolocationService,
        remoteRepository: remote,
        retryInterval: const Duration(milliseconds: 20),
      );

      await provider.initialize();
      await provider.syncCompletion;
      await waitUntil(() async {
        final clients = await localService.getClients();
        return clients.isNotEmpty && clients.single.isSynced;
      });

      expect(remote.attempts, greaterThanOrEqualTo(2));
      expect(remote.upserted, hasLength(1));

      provider.dispose();
    },
  );

  test(
    'merges realtime inserts into memory and local DB without duplicates',
    () async {
      final controller = StreamController<List<Client>>.broadcast();
      final remote = _FakeRemoteRepository(stream: controller.stream);
      final provider = QueueProvider(
        localService: localService,
        geolocationService: geolocationService,
        remoteRepository: remote,
      );

      await provider.initialize();

      final remoteClient = buildClient(
        id: 'remote-1',
        name: 'Remote Client',
        lat: 1.2345,
        lng: 6.789,
      );
      controller.add([remoteClient]);
      controller.add([remoteClient]);

      await waitUntil(
        () async => (await localService.getClients()).any(
          (client) => client.id == 'remote-1',
        ),
      );

      final stored = await localService.getClients();

      expect(provider.clients.where((c) => c.id == 'remote-1'), hasLength(1));
      expect(stored.where((c) => c.id == 'remote-1'), hasLength(1));
      expect(stored.single.isSynced, isTrue);
      expect(stored.single.lat, 1.2345);
      expect(provider.clients.single.isSynced, isTrue);
      expect(remote.upserted, isEmpty);

      await controller.close();
      provider.dispose();
    },
  );

  test('cancels the realtime subscription on dispose', () async {
    final remote = _CancelTrackingRemoteRepository();
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      remoteRepository: remote,
    );

    await provider.initialize();
    await Future<void>.delayed(Duration.zero);
    provider.dispose();

    await waitUntil(() async => remote.cancelled);
    await remote.controller.close();
  });
}
