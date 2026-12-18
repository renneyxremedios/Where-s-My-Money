import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager_android/workmanager_android.dart';
import 'package:workmanager_platform_interface/workmanager_platform_interface.dart';

import 'account_api.dart';
import 'offline_accounts.dart';

@pragma('vm:entry-point')
void syncDispatcher() {
  WidgetsFlutterBinding.ensureInitialized();
  WorkmanagerFlutterApi.setUp(_Worker());
  unawaited(WorkmanagerHostApi().notifyBackgroundChannelInitialized());
}

class _Worker implements WorkmanagerFlutterApi {
  @override
  Future<void> backgroundChannelInitialized() async {}
  @override
  Future<void> onTaskStopped(String taskName, int stopReason) async {}
  @override
  Future<void> onProgressUpdate(
    String name,
    Map<String?, Object?>? progress,
  ) async {}
  @override
  Future<bool> executeTask(
    String taskName,
    Map<String?, Object?>? inputData,
  ) async {
    final api = AccountApi.forApp();
    if (api == null) return true;
    try {
      final vault = AccountVault(api.scope);
      return await uploadPending(vault, api);
    } catch (_) {
      return false;
    } finally {
      api.close();
    }
  }
}

Future<bool> uploadPending(
  AccountVault vault,
  AccountApi api, {
  String? except,
}) async {
  // Web profiles share one browser session. Only sync the selected profile.
  if (kIsWeb) return true;
  try {
    var success = true;
    for (final p in AccountVault.profiles(await vault.read())) {
      if (p['id'] == except ||
          !AccountVault.unlocked(p) ||
          !AccountVault.pending(p)) {
        continue;
      }
      final cloud = OfflineLedger(vault, api, p);
      try {
        await cloud.sync();
        if (cloud.pending &&
            cloud.status.value != SyncStatus.conflict &&
            cloud.status.value != SyncStatus.login) {
          success = false;
        }
      } finally {
        cloud.api.close();
      }
    }
    return success;
  } catch (_) {
    return false;
  }
}

Future<void> scheduleUpload() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    final manager = WorkmanagerAndroid();
    await manager.initialize(syncDispatcher);
    await manager.registerOneOffTask(
      'money-upload',
      'upload',
      existingWorkPolicy: ExistingWorkPolicy.replace,
      initialDelay: const Duration(seconds: 20),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  } catch (_) {
    // The encrypted queue is also retried by the foreground app.
  }
}
