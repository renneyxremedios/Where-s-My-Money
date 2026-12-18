const privacySections = [
  (
    title: 'Guest and account data',
    text:
        'Guest ledgers are stored in this app on your device or in this '
        'browser. Signing in stores your account name, email, and account '
        'ledger in Neon. Ledgers can contain transactions, balances, plans, '
        'loans and their terms, loan contacts, notes, custom images, and location pins you add. '
        'You can choose whether to copy guest records into an account. '
        'This device keeps encrypted account records for offline use. Anyone with access to the unlocked app can open previously signed-in accounts for up to seven days after online verification. '
        'Changes sync automatically when connected. Signing out keeps pending changes on this device until you sign back in. Clearing app or browser data removes unsynced changes.',
  ),
  (
    title: 'Services used',
    text:
        'Cloudflare serves the hosted app and its account API. Neon stores '
        'account data and verifies sign-in. The configured email provider '
        'delivers verification and password reset codes. The hosting and '
        'authentication services may process request details, such as your IP '
        'address, to operate the service and limit misuse.',
  ),
  (
    title: 'Location and backups',
    text:
        'Location is requested when you choose to add a pin. A pin is saved '
        'with its transaction. Opening it in Google Maps shares the coordinates '
        'with Google. Exported JSON files contain your ledger in readable form. '
        'Keep them somewhere private and delete copies you no longer need.',
  ),
  (
    title: 'Retention and deletion',
    text:
        'Your cloud ledger is stored while your account exists. In Me → Settings, choose '
        'Delete account, enter your password, and type DELETE to remove the account '
        'and its cloud ledger. Deleted data can remain in recovery backups '
        'until the configured retention period expires. Guest data and files '
        'you exported are separate. Clear this site’s data in your browser or '
        'clear the app’s data on your device to remove a local guest ledger.',
  ),
];
