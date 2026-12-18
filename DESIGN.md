# Where’s My Money? design

Use this guide when adding or changing screens, controls, or ledger flows. Reuse the light and dark themes, DM Sans, category icons, and `Panel` in `lib/design.dart`.

## Navigation and layout

- Keep **Today**, **Ledger**, **Insights**, **Plans**, and **Me** in that order in the bottom navigation at every screen width. Keep the footer outside the scrolling content and respect the device safe area.
- Start each tab with its page content. Use the time-based greeting as the Today heading. Use short page titles on the other tabs. Reserve app bars for pushed screens that need a back action.
- Align the headings on Today, Ledger, Insights, Plans, and Me with the leading edge of their content, including on phones.
- Put Settings and read-only History under **Me**. Keep the **Ledger** filters on one row, starting with **All** and **Receivables**. Show up to five filters where space allows and move the rest into **More** on narrow screens. Use the app’s surface color, outline, and rounded corners for the menu. Place a blue action after **More**. Use the same rounded rectangular shape for **Custom** in transaction filters and **Add account** in Receivables. Use a rounded rectangle for each day’s **Total**. Keep the green **Cash In** and red **Cash Out** pills above the footer. History shares the Ledger page heading, margins, and tabbed panel, with a back button beside its title. It shows and filters saved transactions, including those in **Other**.
- Use the supplied wallet logo at `web/icons/wallet-logo.png` via `BrandIcon`. Keep it recognizable on the balance card. Start signed-out users at the full-page sign-in screen and offer **Continue as guest** alongside account access. Restore a valid account session directly into the app shell.
- Reuse the existing surface, outline, text, and accent colors. Reserve the blue gradient for the balance card. Keep full-width forms and cards constrained on larger screens, and let content wrap on narrow screens and with larger text.
- Leave a gap below the new password field before its strength meter. Fill one of three segments in light red for Weak, two in yellow for Moderate, and all three in green for Strong. Keep the strength label visible so the meaning is clear without color.
- Keep text and actions that help someone understand, navigate, or complete a task. Today uses Quick add, Ledger offers the full transaction form, and Insights shows spending summaries and the spending trend.
- Use the rounded Me card surface and outline in Ledger, Insights, and Plans. Keep the tab row compact, with rounded top corners. Use a tinted tab-row background in light mode. In dark mode, keep unselected tabs transparent at rest and on hover. Outline the content card and leave a gap in its top border beneath the selected tab. Use the card surface and outline on the selected tab’s top and sides, with its bottom edge open to the content. In Plans, show the list and add action for the selected Income, Expenses, or Loans tab.

## Transactions and money

- In **Quick add**, place Food, Transport, Receivables, and a circular blue button labeled **Custom** on one row. Match the top spacing of the balance card. In the custom category dialog, keep the first five icons visible and animate the height of the remaining rows when the chevron is used. Use a chevron at the bottom of the panel to reveal saved custom categories above it, on the same surface as the rest of the panel. Highlight the full width of the footer on hover. In the transaction form, put the sliding **Transaction type** control beside the fixed category. Use the same green and red as the Ledger actions. The sliding selection provides pointer feedback. Follow with amount, money type, optional note, and save. Record the local date and time at save.
- On Ledger, a selected category stays fixed when adding or editing a transaction in that category. In the full picker, keep **Custom** last and open the same custom category form as Quick add. Order the full Cash In and Cash Out forms as category, amount, money type, date, time, location, and note. Use a rectangular input-style location button. Keep a clear gap between save and delete.
- Keep empty accounts in **Receivables** until the user opens a person, taps the red Delete account button at the bottom, and confirms deletion. Accounts with loans can be removed and restored without changing transactions. In Ledger’s **Receivables**, start with the person picker. Record every Cash Out as a separate loan. For Cash In, let the user choose the loan after selecting the person. Keep existing repayments on their previous allocation. On Today, place one editable person field with a saved-person dropdown below the Cash In and Cash Out switch. Cash Out can use a new name, and Cash In uses a saved person. Both options ask for an amount and allow a note. List repayments under each loan with the amount applied, payment method, local date and time, newest first. Show each loan’s original money type, date, notes, amount lent, and remaining balance in the account details. Use red **Unpaid**, yellow **Partially Paid**, and green **Paid**. Loans affect available money and stay outside spending summaries. A loan entered before an opening balance starts balance tracking from zero.
- Label money types **Cash**, **Debit**, and **E-wallet**. Default to Cash and allow a custom name. Reuse matching names case-insensitively. Record the type alongside the amount so backups retain it.
- Use centered dialogs for app forms and settings. **Money breakdown** shows total available money and the current balance by type above the original deposit history. Add credits and subtract tracked expenses, including repayments and loans, using the type on each transaction. Classify earlier untyped manual funds as Cash.
- Track loans the user owes in **Plans**. Record the lender, principal, repayment frequency, origination date, final deadline, and any agreed one-time late interest. Loan records do not post transactions.
- Use the stored ledger currency for amounts. Pick the greeting language from the currency, with English for shared currencies that have no single assigned language. Use local time: morning from 5:00 to 11:59, noon from 12:00 to 12:59, afternoon from 13:00 to 16:59, and evening from 17:00 to 4:59.
- Keep amounts as integer hundredths, transaction dates local, and planned entries posted atomically with their next dates. Read existing backups and keep appearance preferences separate from ledger data.

## Development preview

Start the developer preview with the local account API, then open **Me → Settings → Device preview** after signing in or continuing as a guest.

```powershell
dart run tool/build_web.dart --device-preview
Set-Location backend
npm run dev:device-preview
```

Open `http://127.0.0.1:8775`. This address has its own browser guest ledger. The usual release preview is at `http://127.0.0.1:8774`.

Choose from small, compact, and tall Android portrait layouts or compact, tall, and large iOS portrait layouts. Choose **Actual size** to reset. Presets show their logical dimensions and width-to-height ratio. They resize the Flutter viewport and approximate safe-area insets. Check the real Android or iOS platform separately for keyboard, device behavior, and physical touch.

The control is off by default and excluded from release builds even when the flag is supplied. The selected viewport lives only in the current session and is never saved to the ledger or a backup.

## Verify a UI change

- Check the narrow and tall layouts with both themes, larger text, and scrolling. Keep important controls visible and reachable with the amount keypad or note keyboard open.
- Verify the actual web release through the local preview server as well as the Flutter tests. Record which mobile checks used browser emulation and which used a physical device.
