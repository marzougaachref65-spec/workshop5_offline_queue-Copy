import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/client.dart';
import '../providers/queue_provider.dart';

class WaitingRoomScreen extends StatefulWidget {
  const WaitingRoomScreen({super.key});

  @override
  State<WaitingRoomScreen> createState() => _WaitingRoomScreenState();
}

class _WaitingRoomScreenState extends State<WaitingRoomScreen> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _addClient(QueueProvider provider) async {
    final name = _nameController.text;
    if (name.trim().isEmpty) {
      return;
    }

    _nameController.clear();
    FocusScope.of(context).unfocus();
    await provider.addClient(name);
  }

  Future<void> _confirmDelete(QueueProvider provider, Client client) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove client'),
        content: Text('Remove ${client.name} from the waiting room?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (shouldDelete ?? false) {
      await provider.deleteClient(client.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<QueueProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Waiting Room'),
        actions: [
          if (!provider.isOfflineMode)
            IconButton(
              tooltip: 'Sync now',
              onPressed: provider.isSyncing
                  ? null
                  : provider.syncUnsyncedClients,
              icon: provider.isSyncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _StatusBar(provider: provider),
            if (provider.errorMessage != null)
              _ErrorBanner(message: provider.errorMessage!),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('client-name-field'),
                          controller: _nameController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addClient(provider),
                          decoration: const InputDecoration(
                            labelText: 'Client name',
                            hintText: 'e.g. Alex Morgan',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        height: 56,
                        child: FilledButton.icon(
                          key: const Key('add-client-button'),
                          onPressed: provider.isAdding
                              ? null
                              : () => _addClient(provider),
                          icon: provider.isAdding
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.person_add_alt_1),
                          label: const Text('Add Client'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _QueueCounter(provider: provider),
                ],
              ),
            ),
            Expanded(
              child: _ClientList(
                provider: provider,
                onDelete: (client) => _confirmDelete(provider, client),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.provider});

  final QueueProvider provider;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final IconData icon;
    final String label;
    final Color background;
    final Color foreground;

    if (provider.isOfflineMode) {
      icon = Icons.cloud_off_outlined;
      label = 'Offline mode - clients are stored on this device';
      background = colorScheme.surfaceContainerHighest;
      foreground = colorScheme.onSurfaceVariant;
    } else if (provider.isSyncing) {
      icon = Icons.sync;
      label = 'Syncing with the server...';
      background = colorScheme.secondaryContainer;
      foreground = colorScheme.onSecondaryContainer;
    } else if (provider.pendingCount > 0) {
      icon = Icons.cloud_upload_outlined;
      label = '${provider.pendingCount} client(s) waiting to sync';
      background = colorScheme.tertiaryContainer;
      foreground = colorScheme.onTertiaryContainer;
    } else {
      icon = Icons.cloud_done_outlined;
      label = 'All clients are synced';
      background = colorScheme.primaryContainer;
      foreground = colorScheme.onPrimaryContainer;
    }

    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      color: colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_outlined,
            color: colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueCounter extends StatelessWidget {
  const _QueueCounter({required this.provider});

  final QueueProvider provider;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: const Icon(Icons.people_alt_outlined),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${provider.queueCount}',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  'Clients in queue',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const Spacer(),
            Chip(
              avatar: Icon(
                provider.isOfflineMode ? Icons.cloud_off : Icons.cloud_queue,
                size: 16,
              ),
              label: Text(
                provider.isOfflineMode
                    ? 'Local only'
                    : '${provider.pendingCount} pending',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientList extends StatelessWidget {
  const _ClientList({required this.provider, required this.onDelete});

  final QueueProvider provider;
  final Future<void> Function(Client client) onDelete;

  @override
  Widget build(BuildContext context) {
    if (provider.isLoading && provider.clients.isEmpty) {
      return const Center(
        key: Key('loading-indicator'),
        child: CircularProgressIndicator(),
      );
    }

    if (provider.clients.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.hourglass_empty,
                size: 56,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                'The waiting room is empty',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Add a client to capture their name and location.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: provider.clients.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final client = provider.clients[index];
        return _ClientCard(
          client: client,
          position: index + 1,
          onDelete: () => onDelete(client),
        );
      },
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({
    required this.client,
    required this.position,
    required this.onDelete,
  });

  final Client client;
  final int position;
  final VoidCallback onDelete;

  String get _locationText {
    if (client.lat != null && client.lng != null) {
      return 'Lat: ${client.lat!.toStringAsFixed(4)}, '
          'Lng: ${client.lng!.toStringAsFixed(4)}';
    }
    return 'Location not captured';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colorScheme.secondaryContainer,
          foregroundColor: colorScheme.onSecondaryContainer,
          child: Text('$position'),
        ),
        title: Text(
          client.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    client.hasLocation
                        ? Icons.place_outlined
                        : Icons.location_off_outlined,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: Text(_locationText)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    client.isSynced
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                    size: 16,
                    color: client.isSynced ? Colors.green : colorScheme.error,
                  ),
                  const SizedBox(width: 4),
                  Text(client.isSynced ? 'Synced' : 'Saved locally - pending'),
                ],
              ),
            ],
          ),
        ),
        trailing: IconButton(
          tooltip: 'Remove ${client.name}',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
        ),
        isThreeLine: true,
      ),
    );
  }
}
