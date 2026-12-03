import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../geolocation_service.dart';
import '../models/client.dart';
import '../services/local_queue_service.dart';
import '../services/remote_client_repository.dart';

class QueueProvider extends ChangeNotifier {
  QueueProvider({
    required this.localService,
    required this.geolocationService,
    this.remoteRepository,
    this.retryInterval = const Duration(seconds: 15),
    String Function()? idGenerator,
    DateTime Function()? clock,
  }) : _idGenerator = idGenerator ?? (() => const Uuid().v4()),
       _clock = clock ?? (() => DateTime.now());

  final LocalQueueDataSource localService;
  final GeolocationService geolocationService;
  final RemoteClientRepository? remoteRepository;
  final Duration retryInterval;
  final String Function() _idGenerator;
  final DateTime Function() _clock;

  List<Client> _clients = const [];
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _isAdding = false;
  bool _disposed = false;
  String? _errorMessage;
  Future<void>? _activeSync;
  StreamSubscription<List<Client>>? _remoteSubscription;
  Timer? _retryTimer;

  List<Client> get clients => List<Client>.unmodifiable(_clients);
  int get queueCount => _clients.length;
  int get pendingCount => _clients.where((client) => !client.isSynced).length;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  bool get isAdding => _isAdding;
  bool get isOfflineMode => remoteRepository == null;
  String? get errorMessage => _errorMessage;

  /// Completes when the most recent synchronization attempt is done.
  Future<void> get syncCompletion => _activeSync ?? Future<void>.value();

  /// Loads local data immediately and then starts remote synchronization in the
  /// background. The UI never waits for the network to display local clients.
  Future<void> initialize() async {
    _isLoading = true;
    _safeNotify();

    try {
      await loadClients();
      await _subscribeToRemote();

      if (remoteRepository != null) {
        _startRetryTimer();
        unawaited(syncUnsyncedClients());
      }
    } catch (error) {
      _errorMessage = 'Could not load the local queue: $error';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> loadClients() async {
    _clients = await localService.getClients();
    _safeNotify();
  }

  Future<void> addClient(String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      _errorMessage = 'Please enter a client name.';
      _safeNotify();
      return;
    }

    if (_isAdding) {
      return;
    }

    _isAdding = true;
    _errorMessage = null;
    _safeNotify();

    try {
      Position? position;
      try {
        position = await geolocationService.getCurrentPosition();
      } catch (_) {
        position = null;
      }

      final client = Client(
        id: _idGenerator(),
        name: trimmedName,
        lat: position?.latitude,
        lng: position?.longitude,
        createdAt: _clock(),
      );

      await localService.insertClientLocally(client);
      _clients = await localService.getClients();
      _isAdding = false;
      _safeNotify();

      if (remoteRepository != null) {
        unawaited(syncUnsyncedClients());
      }
    } catch (error) {
      _isAdding = false;
      _errorMessage = 'Could not save the client locally: $error';
      _safeNotify();
    }
  }

  Future<void> deleteClient(String id) async {
    try {
      await localService.deleteClient(id);
      _clients = _clients.where((client) => client.id != id).toList();
      _safeNotify();
    } catch (error) {
      _errorMessage = 'Could not remove the client: $error';
      _safeNotify();
      return;
    }

    final remote = remoteRepository;
    if (remote == null) {
      return;
    }

    try {
      await remote.deleteClient(id);
    } catch (_) {
      _errorMessage =
          'Client removed locally. The server copy will be cleaned up later.';
      _safeNotify();
    }
  }

  /// Uploads every unsynced client one by one. A failure on one record is
  /// isolated so the remaining records can still be synchronized.
  Future<void> syncUnsyncedClients() {
    final remote = remoteRepository;
    if (remote == null) {
      return Future<void>.value();
    }

    if (_isSyncing) {
      return _activeSync ?? Future<void>.value();
    }

    final future = _performSync(remote);
    _activeSync = future;
    return future;
  }

  Future<void> _performSync(RemoteClientRepository remote) async {
    _isSyncing = true;
    _errorMessage = null;
    _safeNotify();

    var hadFailure = false;

    try {
      final unsynced = await localService.getUnsyncedClients();

      for (final client in unsynced) {
        try {
          await remote.upsertClient(client);
          await localService.markClientAsSynced(client.id);
          _replaceClient(client.copyWith(isSynced: true));
        } catch (_) {
          hadFailure = true;
        }
      }
    } catch (error) {
      hadFailure = true;
      _errorMessage = 'Synchronization failed: $error';
    } finally {
      _isSyncing = false;

      if (hadFailure) {
        final remaining = await localService.getUnsyncedClients();
        _errorMessage = remaining.isEmpty
            ? _errorMessage
            : '${remaining.length} client(s) saved locally and waiting to sync.';
      } else {
        _clients = await localService.getClients();
      }

      _safeNotify();
    }
  }

  void _startRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = Timer.periodic(retryInterval, (_) {
      if (_disposed || _isSyncing || pendingCount == 0) {
        return;
      }
      unawaited(syncUnsyncedClients());
    });
  }

  Future<void> _subscribeToRemote() async {
    final remote = remoteRepository;
    if (remote == null) {
      return;
    }

    await _remoteSubscription?.cancel();

    try {
      _remoteSubscription = remote.watchClients().listen(
        _mergeRemoteClients,
        onError: (_) {},
      );
    } catch (_) {
      _remoteSubscription = null;
    }
  }

  void _mergeRemoteClients(List<Client> remoteClients) {
    final merged = <String, Client>{
      for (final client in _clients) client.id: client,
    };

    for (final remoteClient in remoteClients) {
      final localClient = merged[remoteClient.id];
      merged[remoteClient.id] = remoteClient.copyWith(
        lat: remoteClient.lat ?? localClient?.lat,
        lng: remoteClient.lng ?? localClient?.lng,
        isSynced: true,
      );
    }

    _clients = merged.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _safeNotify();

    unawaited(_persistRemoteClients(remoteClients));
  }

  Future<void> _persistRemoteClients(List<Client> remoteClients) async {
    try {
      for (final client in remoteClients) {
        await localService.insertClientLocally(client.copyWith(isSynced: true));
      }
    } catch (_) {}
  }

  void _replaceClient(Client updated) {
    final index = _clients.indexWhere((client) => client.id == updated.id);
    if (index == -1) {
      return;
    }

    final updatedClients = List<Client>.of(_clients);
    updatedClients[index] = updated;
    _clients = updatedClients;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    unawaited(_remoteSubscription?.cancel());
    super.dispose();
  }
}
