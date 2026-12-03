import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workshop5_offline_queue/models/client.dart';
import 'package:workshop5_offline_queue/services/local_queue_service.dart';

void main() {
  sqfliteFfiInit();

  late LocalQueueService service;
  late DatabaseFactory factory;

  setUp(() async {
    factory = createDatabaseFactoryFfi();
    service = await LocalQueueService.open(
      databaseFactory: factory,
      inMemory: true,
    );
  });

  tearDown(() async {
    await service.close();
  });

  Client buildClient({
    String id = 'client-1',
    String name = 'Alice',
    double? lat,
    double? lng,
    bool isSynced = false,
  }) {
    return Client(
      id: id,
      name: name,
      lat: lat,
      lng: lng,
      createdAt: DateTime.utc(2026, 1, 1, 12),
      isSynced: isSynced,
    );
  }

  test('inserts a client and retrieves it locally', () async {
    await service.insertClientLocally(
      buildClient(lat: 37.7749, lng: -122.4194),
    );

    final clients = await service.getClients();

    expect(clients, hasLength(1));
    expect(clients.single.id, 'client-1');
    expect(clients.single.name, 'Alice');
    expect(clients.single.lat, 37.7749);
    expect(clients.single.lng, -122.4194);
    expect(clients.single.isSynced, isFalse);
  });

  test('retrieves only unsynced clients', () async {
    await service.insertClientLocally(buildClient(id: 'pending'));
    await service.insertClientLocally(
      buildClient(id: 'synced', name: 'Bob', isSynced: true),
    );

    final unsynced = await service.getUnsyncedClients();

    expect(unsynced, hasLength(1));
    expect(unsynced.single.id, 'pending');
  });

  test('marks a client as synced', () async {
    await service.insertClientLocally(buildClient());

    await service.markClientAsSynced('client-1');

    final clients = await service.getClients();
    expect(clients.single.isSynced, isTrue);
    expect(await service.getUnsyncedClients(), isEmpty);
  });

  test('keeps records when a client is deleted only on request', () async {
    await service.insertClientLocally(buildClient(id: 'one'));
    await service.insertClientLocally(buildClient(id: 'two'));

    await service.deleteClient('one');

    final clients = await service.getClients();
    expect(clients, hasLength(1));
    expect(clients.single.id, 'two');
  });

  test('database instances are isolated from each other', () async {
    final otherService = await LocalQueueService.open(
      databaseFactory: createDatabaseFactoryFfi(),
      inMemory: true,
    );

    await service.insertClientLocally(buildClient());
    final otherClients = await otherService.getClients();

    expect(otherClients, isEmpty);

    await otherService.close();
  });
}
