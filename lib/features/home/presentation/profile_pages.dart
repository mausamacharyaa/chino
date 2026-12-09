import 'dart:async';

import 'package:flutter/material.dart';

import '../../auth/data/auth_api_service.dart';
import '../../auth/data/auth_controller.dart';
import '../data/backend_health.dart';
import '../data/home_api_service.dart';
import '../data/home_repository.dart';

class AccountDetailsPage extends StatefulWidget {
  const AccountDetailsPage({super.key, required this.authController});

  final AuthController? authController;

  @override
  State<AccountDetailsPage> createState() => _AccountDetailsPageState();
}

class _AccountDetailsPageState extends State<AccountDetailsPage> {
  AuthUser? _account;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAccount());
  }

  Future<void> _loadAccount() async {
    final controller = widget.authController;
    if (controller == null) {
      setState(() {
        _error = 'No authenticated account is available.';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final account = await AuthApiService(dio: controller.dio).getCurrentUser();
      if (!mounted) return;
      setState(() {
        _account = account;
        _isLoading = false;
      });
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account details')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ProfilePageError(message: _error!, onRetry: _loadAccount)
          : _account == null
          ? const Center(child: Text('Account information is unavailable.'))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email'),
                  subtitle: Text(_account!.email),
                ),
                ListTile(
                  leading: const Icon(Icons.fingerprint_rounded),
                  title: const Text('Account ID'),
                  subtitle: SelectableText(_account!.id),
                ),
              ],
            ),
    );
  }
}

class ServerStoragePage extends StatefulWidget {
  const ServerStoragePage({super.key, required this.healthRepository});

  final HomeRepository healthRepository;

  @override
  State<ServerStoragePage> createState() => _ServerStoragePageState();
}

class _ServerStoragePageState extends State<ServerStoragePage> {
  BackendHealth? _health;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadHealth());
  }

  Future<void> _loadHealth() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final health = await widget.healthRepository.getHealth();
      if (!mounted) return;
      setState(() {
        _health = health;
        _isLoading = false;
      });
    } on HomeApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Server storage')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ProfilePageError(message: _error!, onRetry: _loadHealth)
          : _health == null
          ? const Center(child: Text('The server returned no storage information.'))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('Available storage'),
                  subtitle: Text(_formatAvailableBytes(_health!.availableBytes)),
                ),
                ListTile(
                  leading: const Icon(Icons.dataset_outlined),
                  title: const Text('Database'),
                  subtitle: Text(_health!.databaseStatus),
                ),
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('Local media storage'),
                  subtitle: Text(_health!.storageStatus),
                ),
              ],
            ),
    );
  }
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help and support')),
      body: const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'TogetherCloud access is limited to the two locally provisioned '
          'accounts. If the server is unavailable, start the FastAPI backend '
          'and check the configured server address in Settings.',
        ),
      ),
    );
  }
}

class _ProfilePageError extends StatelessWidget {
  const _ProfilePageError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

String _formatAvailableBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
  var value = bytes.toDouble();
  var unitIndex = -1;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return '${value.toStringAsFixed(1)} ${units[unitIndex]}';
}
