import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _copyServerAddress(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: apiBaseUrl));
    } on PlatformException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not copy the server address.')));
      return;
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Copying is not supported on this device.')));
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Server address copied.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Connection', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Server address'),
            subtitle: SelectableText(apiBaseUrl),
            trailing: IconButton(
              tooltip: 'Copy server address',
              onPressed: () => _copyServerAddress(context),
              icon: const Icon(Icons.copy_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The server address is set with API_BASE_URL when TogetherCloud '
            'is launched.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
