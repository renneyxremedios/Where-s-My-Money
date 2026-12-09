# Where’s My Money? design

Use this guide when adding or changing screens, controls, or ledger flows. Reuse the light and dark themes, DM Sans, category icons, and `Panel` in `lib/design.dart`.

## Navigation and layout

- Keep **Today**, **Ledger**, **Insights**, **Plans**, and **Me** in that order in the bottom navigation at every screen width. Keep the footer outside the scrolling content and respect the device safe area.
- Start each tab with its page content. Use the time-based greeting as the Today heading. Use short page titles on the other tabs. Reserve app bars for pushed screens that need a back action.
- Put Settings and read-only History under **Me**. Keep the **Ledger** filters on one row, starting with **All** and **Receivables**. Show up to five filters where space allows and move the rest into **More** on narrow screens. Use the app’s surface color, outline, and rounded corners for the menu. Keep **Other** last. Keep the green **Cash In** and red **Cash Out** pills above the footer. History shows saved transactions and offers viewing and filtering.
- Use the supplied wallet logo at `web/icons/wallet-logo.png` via `BrandIcon`. Keep it recognizable on the balance card. Check the Flutter and web startup screens if the shared logo changes.
- Reuse the existing surface, outline, text, and accent colors. Reserve the blue gradient for the balance card. Keep full-width forms and cards constrained on larger screens, and let content wrap on narrow screens and with larger text.
- Keep text and actions that help someone understand, navigate, or complete a task. Today uses Quick add, Ledger offers the full transaction form, and Insights shows spending summaries and the spending trend.

## Transactions and money

- In **Quick add**, put the sliding **Transaction type** control beside the fixed category. Use the same green and red as the Ledger actions. The sliding selection provides pointer feedback. Follow with amount, optional note, and save. Record the local date and time at save.
- On Ledger, a selected category stays fixed when adding or editing a transaction in that category. In the full picker, keep **Other** last and open the same custom category form as Quick add. Order the full Cash In and Cash Out forms as category, amount, money type, date, time, location, and note. Use a rectangular input-style location button. Keep a clear gap between save and delete.
- In **Receivables**, start with the person picker. Record every Cash Out as a separate loan. For Cash In, let the user choose the loan after selecting the person. Keep existing repayments on their previous allocation. Show each loan’s date, notes, amount lent, and remaining balance in the account details. Use red **Unpaid**, yellow **Partially Paid**, and green **Paid**. Loans affect available money and stay outside spending summaries. A loan entered before an opening balance starts balance tracking from zero.
- Label money types **Cash**, **Debit**, and **E-wallet**. Default to Cash and allow a custom name. Reuse matching names case-insensitively. Record the type alongside the amount so backups retain it.
- The **Money breakdown** shows the total manual funds added for each type, including the starting balance. It represents gross deposits. The available balance continues to account for spending and scheduled income across the whole ledger. Classify earlier untyped manual funds as Cash.
- Use the stored ledger currency for amounts. Pick the greeting language from the currency, with English for shared currencies that have no single assigned language. Use local time: morning from 5:00 to 11:59, noon from 12:00 to 12:59, afternoon from 13:00 to 16:59, and evening from 17:00 to 4:59.
- Keep amounts as integer hundredths, transaction dates local, and planned entries posted atomically with their next dates. Read existing backups and keep appearance preferences separate from ledger data.

## Development preview

Opt into the private **Me → Settings → Device preview** control in a local development build.

```powershell
flutter run -d edge --dart-define=MONEY_DEVICE_PREVIEW=true
```

Choose a compact or tall Android or iOS portrait viewport, then choose **Actual size** to reset. Presets show their logical dimensions and width-to-height ratio. They resize the Flutter viewport and approximate safe-area insets. Check the real Android or iOS platform separately for keyboard, device behavior, and physical touch.

The control is off by default and excluded from release builds even when the flag is supplied. The selected viewport lives only in the current session and is never saved to the ledger or a backup.

## Verify a UI change

- Check the narrow and tall layouts with both themes, larger text, and scrolling. Keep important controls visible and reachable with the amount keypad or note keyboard open.
- Verify the actual web release through the local preview server as well as the Flutter tests. Record which mobile checks used browser emulation and which used a physical device.
