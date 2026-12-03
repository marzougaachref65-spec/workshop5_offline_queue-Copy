import '../models/client.dart';

abstract class RemoteClientRepository {
  Future<void> upsertClient(Client client);

  Future<void> deleteClient(String id);

  Stream<List<Client>> watchClients();
}
