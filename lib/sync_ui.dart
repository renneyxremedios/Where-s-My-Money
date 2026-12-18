part of 'main.dart';

extension _SyncUi on _TrackerHomeState {
  void stopSync() {
    retryTimer?.cancel();
    expiryTimer?.cancel();
    unawaited(connectivity?.cancel());
    connectivity = null;
    disconnected = false;
  }

  void startSync() {
    final cloud = offline;
    if (cloud == null) return;
    stopSync();
    guardDeadline(cloud);
    connectivity = Connectivity().onConnectivityChanged.listen((results) {
      if (!mounted || cloud != offline) return;
      if (results.contains(ConnectivityResult.none)) {
        if (!disconnected) {
          notice('You’re offline. Changes will be saved on this device.');
        }
        disconnected = true;
        cloud.status.value = SyncStatus.offline;
      } else {
        if (disconnected) notice('Back online. Syncing your changes…');
        unawaited(synchronize());
      }
    }, onError: (_) {});
    if (cloud.pending) unawaited(scheduleUpload());
    unawaited(synchronize());
  }

  void guardDeadline(OfflineLedger cloud) {
    expiryTimer?.cancel();
    expiryTimer = Timer(cloud.deadline.difference(DateTime.now()), synchronize);
  }

  void queueSync() {
    if (offline == null) return;
    unawaited(scheduleUpload());
    retryTimer?.cancel();
    retryTimer = Timer(const Duration(milliseconds: 250), synchronize);
  }

  Future<void> synchronize() async {
    final cloud = offline;
    if (cloud == null || !mounted) return;
    retryTimer?.cancel();
    final locked = !cloud.valid;
    if (locked) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      setValidating(true);
    }
    final pending = cloud.pending;
    await cloud.sync();
    if (!mounted || cloud != offline) return;
    if (!cloud.valid) {
      await leaveAccount();
      if (mounted) {
        setValidating(false);
        notice(
          'Sign in online to unlock your account. Pending changes are saved.',
        );
      }
      return;
    }
    if (locked) setValidating(false);
    guardDeadline(cloud);
    final state = cloud.status.value;
    if (state == SyncStatus.synced ||
        state == SyncStatus.conflict ||
        state == SyncStatus.login) {
      otherUploads ??= uploadPending(
        cloud.vault,
        widget.accounts!,
        except: cloud.user.id,
      ).whenComplete(() => otherUploads = null);
    }
    if (state == SyncStatus.offline && !disconnected) {
      disconnected = true;
      notice('You’re offline. Changes will be saved on this device.');
    }
    if (state == SyncStatus.synced) {
      if (disconnected || pending) notice('All changes synced.');
      disconnected = false;
    }
    if (!saving &&
        cloud.initialized &&
        (loadError ||
            cloud.data['local'] != raw ||
            ledger?.schedules.any((s) => !s.nextDate.isAfter(today)) == true)) {
      await load();
    }
    if (mounted && offline == cloud) {
      retryTimer?.cancel();
      retryTimer = Timer(
        state == SyncStatus.conflict ? const Duration(minutes: 1) : cloud.retry,
        synchronize,
      );
    }
  }

  Future<void> chooseAccount() async {
    final store = vault!;
    try {
      final profiles = AccountVault.profiles(await store.read())
          .where(AccountVault.unlocked);
      if (!mounted) return;
      final choice = await showWindow<String>(
        DialogContent(
          title: 'Switch account',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final profile in profiles)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(profile['email']),
                  trailing: offline?.user.id == profile['id']
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, profile['id']),
                ),
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: const Text('Sign in online'),
                onTap: () => Navigator.pop(context, ''),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      if (choice.isEmpty) {
        await signIn();
        return;
      }
      final selected = await store.update((state) {
        final p = AccountVault.profile(state, choice);
        if (p == null || !AccountVault.unlocked(p)) throw StateError('Expired');
        state['active'] = choice;
        return p;
      });
      if (!mounted) return;
      final cloud = OfflineLedger(store, widget.accounts!, selected);
      switchLedger(cloud);
      await load();
      if (mounted && offline == cloud) startSync();
    } catch (_) {
      notice('Connect and sign in again to open this account.');
    }
  }

  String syncLabel(SyncStatus state) => switch (state) {
    SyncStatus.synced => 'All changes synced',
    SyncStatus.pending => 'Pending sync',
    SyncStatus.syncing => 'Syncing…',
    SyncStatus.offline => 'Offline',
    SyncStatus.failed => 'Sync failed',
    SyncStatus.conflict => 'Review changes',
    SyncStatus.login => 'Sign in to sync',
  };
  Widget syncIcon(SyncStatus state) => switch (state) {
    SyncStatus.synced => const Icon(
      Icons.cloud_done_outlined,
      color: Colors.green,
    ),
    SyncStatus.pending => const Icon(
      Icons.cloud_upload_outlined,
      color: Colors.amber,
    ),
    SyncStatus.syncing => const SizedBox.square(
      dimension: 19,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
    SyncStatus.offline => const Icon(
      Icons.cloud_off_outlined,
      color: Colors.grey,
    ),
    _ => const Icon(Icons.cloud_off_outlined, color: Colors.red),
  };
  Widget syncButton(OfflineLedger cloud) => ValueListenableBuilder(
    valueListenable: cloud.status,
    builder: (context, state, _) => IconButton(
      tooltip: syncLabel(state),
      icon: syncIcon(state),
      onPressed: () => syncWindow(cloud),
    ),
  );
  Widget syncTile(OfflineLedger cloud) => ValueListenableBuilder(
    valueListenable: cloud.status,
    builder: (context, state, _) => ListTile(
      leading: syncIcon(state),
      title: Text(syncLabel(state)),
      subtitle: Text(lastSyncLabel(cloud)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => syncWindow(cloud),
    ),
  );
  String lastSyncLabel(OfflineLedger cloud) => cloud.lastSync == null
      ? 'No completed sync'
      : 'Last synced ${DateFormat.yMMMd().add_jm().format(cloud.lastSync!)}';

  Future<void> syncWindow(OfflineLedger cloud) async {
    final action = await showWindow<String>(
      ValueListenableBuilder(
        valueListenable: cloud.status,
        builder: (context, state, _) {
          final diff = cloud.diff;
          return DialogContent(
            title: 'Synchronization',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Row(
                  children: [
                    syncIcon(state),
                    const SizedBox(width: 10),
                    Expanded(child: Text(syncLabel(state))),
                  ],
                ),
                Text(lastSyncLabel(cloud)),
                Text(
                  'Offline access until ${DateFormat.yMMMd().add_jm().format(cloud.deadline)}',
                ),
                if (cloud.pending) ...[
                  const Divider(),
                  Text(
                    'Pending changes (${diff.changes.length})',
                    style: lettering(16, weight: FontWeight.bold),
                  ),
                  for (final change in diff.changes) Text(change),
                ],
                if (diff.conflicts.isNotEmpty)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, 'review'),
                    child: const Text('Resolve conflicts'),
                  ),
                if (state == SyncStatus.login)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, 'login'),
                    child: const Text('Sign in'),
                  ),
                OutlinedButton(
                  onPressed: state == SyncStatus.syncing ? null : synchronize,
                  child: const Text('Sync now'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (!mounted || offline != cloud) return;
    if (action == 'login') await signIn();
    if (action != 'review') return;
    final reviewed = cloud.data;
    final choices = <String, bool>{};
    while (mounted && cloud == offline) {
      final merge = LedgerMerge(
        reviewed['base'],
        reviewed['local'],
        reviewed['remote'],
        choices: choices,
      );
      if (merge.conflicts.isEmpty) break;
      final conflict = merge.conflicts.first;
      final keepLocal = await showWindow<bool>(
        DialogContent(
          title: 'Resolve conflict',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text(
                conflict.label,
                style: lettering(17, weight: FontWeight.bold),
              ),
              Text(conflict.local),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Keep this device'),
              ),
              const Divider(),
              Text(conflict.remote),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep online version'),
              ),
            ],
          ),
        ),
      );
      if (keepLocal == null) return;
      choices[conflict.key] = keepLocal;
    }
    if (!mounted || cloud != offline) return;
    try {
      await cloud.resolve(reviewed, choices);
      await load();
      queueSync();
    } catch (_) {
      notice('Records changed. Review the latest changes and try again.');
    }
  }
}
