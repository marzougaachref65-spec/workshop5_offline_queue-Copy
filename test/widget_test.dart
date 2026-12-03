import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:workshop5_offline_queue/models/client.dart';
import 'package:workshop5_offline_queue/providers/queue_provider.dart';
import 'package:workshop5_offline_queue/screens/waiting_room_screen.dart';
import 'package:workshop5_offline_queue/services/local_queue_service.dart';

import 'mocks.mocks.dart';

class _FakeLocalQueueService implements LocalQueueDataSource {
  final List<Client> _clients = [];

  @override
  Future<void> insertClientLocally(Client client) async {
    _clients.removeWhere((existing) => existing.id == client.id);
    _clients.add(client);
  }

  @override
  Future<List<Client>> getClients() async {
    final sorted = List<Client>.of(_clients)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return sorted;
  }

  @override
  Future<List<Client>> getUnsyncedClients() async {
    final clients = await getClients();
    return clients.where((client) => !client.isSynced).toList();
  }

  @override
  Future<void> markClientAsSynced(String id) async {
    final index = _clients.indexWhere((client) => client.id == id);
    if (index != -1) {
      _clients[index] = _clients[index].copyWith(isSynced: true);
    }
  }

  @override
  Future<void> deleteClient(String id) async {
    _clients.removeWhere((client) => client.id == id);
  }

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeLocalQueueService localService;
  late MockGeolocationService geolocationService;

  setUp(() {
    localService = _FakeLocalQueueService();
    geolocationService = MockGeolocationService();
  });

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

  Future<QueueProvider> pumpWaitingRoom(WidgetTester tester) async {
    final provider = QueueProvider(
      localService: localService,
      geolocationService: geolocationService,
      idGenerator: () => 'new-client',
    );
    await provider.initialize();
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<QueueProvider>.value(
        value: provider,
        child: const MaterialApp(home: WaitingRoomScreen()),
      ),
    );
    await tester.pumpAndSettle();

    return provider;
  }

  testWidgets('shows the app title and empty state', (tester) async {
    await pumpWaitingRoom(tester);

    expect(find.text('Local Waiting Room'), findsOneWidget);
    expect(find.text('The waiting room is empty'), findsOneWidget);
    expect(find.text('Clients in queue'), findsOneWidget);
  });

  testWidgets('displays latitude and longitude to four decimal places', (
    tester,
  ) async {
    await localService.insertClientLocally(
      buildClient(lat: 37.7749, lng: -122.4194123),
    );

    await pumpWaitingRoom(tester);

    expect(find.text('Lat: 37.7749, Lng: -122.4194'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets('shows a missing location message when coordinates are absent', (
    tester,
  ) async {
    await localService.insertClientLocally(buildClient());

    await pumpWaitingRoom(tester);

    expect(find.text('Location not captured'), findsOneWidget);
  });

  testWidgets('adds a client with mocked geolocation from the UI', (
    tester,
  ) async {
    when(geolocationService.getCurrentPosition()).thenAnswer(
      (_) async => Position(
        latitude: 51.5074,
        longitude: -0.1278,
        timestamp: DateTime.utc(2026, 1, 1, 12),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );

    await pumpWaitingRoom(tester);

    await tester.enterText(
      find.byKey(const Key('client-name-field')),
      'Jordan',
    );
    await tester.tap(find.byKey(const Key('add-client-button')));
    await tester.pumpAndSettle();

    expect(find.text('Jordan'), findsOneWidget);
    expect(find.text('Lat: 51.5074, Lng: -0.1278'), findsOneWidget);

    final stored = await localService.getClients();
    expect(stored, hasLength(1));
    expect(stored.single.name, 'Jordan');
  });

  testWidgets('deletes a client after confirmation', (tester) async {
    await localService.insertClientLocally(buildClient());

    await pumpWaitingRoom(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsNothing);
    expect(find.text('The waiting room is empty'), findsOneWidget);
    expect(await localService.getClients(), isEmpty);
  });
}
