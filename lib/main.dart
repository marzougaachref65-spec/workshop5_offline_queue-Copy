import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'geolocation_service.dart';
import 'providers/queue_provider.dart';
import 'screens/waiting_room_screen.dart';
import 'services/local_queue_service.dart';
import 'services/remote_client_repository.dart';
import 'services/supabase_client_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _initializeDatabaseFactory();

  RemoteClientRepository? remoteRepository;
  if (SupabaseConfig.hasPrivilegedKey) {
    debugPrint(
      'Supabase configuration rejected: supply a publishable (anon) key, '
      'not a secret or service_role key. Running in offline mode.',
    );
  }
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
    remoteRepository = SupabaseClientRepository(Supabase.instance.client);
  }

  final localQueueService = await LocalQueueService.open();

  runApp(
    WaitingRoomApp(
      localQueueService: localQueueService,
      remoteRepository: remoteRepository,
    ),
  );
}

void _initializeDatabaseFactory() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.windows:
    case TargetPlatform.linux:
    case TargetPlatform.macOS:
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      break;
    case TargetPlatform.android:
    case TargetPlatform.iOS:
    case TargetPlatform.fuchsia:
      break;
  }
}

class WaitingRoomApp extends StatelessWidget {
  const WaitingRoomApp({
    super.key,
    required this.localQueueService,
    this.remoteRepository,
  });

  final LocalQueueService localQueueService;
  final RemoteClientRepository? remoteRepository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => QueueProvider(
        localService: localQueueService,
        geolocationService: const GeolocationService(),
        remoteRepository: remoteRepository,
      )..initialize(),
      child: MaterialApp(
        title: 'Local Waiting Room',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
          useMaterial3: true,
        ),
        home: const WaitingRoomScreen(),
      ),
    );
  }
}
