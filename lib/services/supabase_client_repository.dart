import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/client.dart';
import 'remote_client_repository.dart';

class SupabaseClientRepository implements RemoteClientRepository {
  SupabaseClientRepository(this._client);

  static const String table = 'clients';

  final SupabaseClient _client;

  @override
  Future<void> upsertClient(Client client) async {
    await _client.from(table).upsert(client.toRemoteMap());
  }

  @override
  Future<void> deleteClient(String id) async {
    await _client.from(table).delete().eq('id', id);
  }

  @override
  Stream<List<Client>> watchClients() {
    return _client
        .from(table)
        .stream(primaryKey: ['id'])
        .map((rows) => rows.map(Client.fromMap).toList(growable: false));
  }
}
