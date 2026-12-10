# SpendChat

Fast, offline-first personal finance tracker for Android and iPhone, built with Flutter.
You can type "Fuel 1200" and the expense is saved. There is no backend, no account, no
paid API and no recurring cost. All data lives in SQLite on the device.

---

## 1. Build the APK on GitHub (no Flutter install needed)

### One-time setup

1. **Create a repository** on GitHub, private is recommended. Upload the *contents* of this folder
   so that `pubspec.yaml` sits at the top level and `.github/workflows/build-apk.yml` is included.
   If you use GitHub's web uploader, make sure the hidden `.github` folder is uploaded too.
2. **Add the signing secrets.** Go to *Settings → Secrets and variables → Actions →
   New repository secret* and add these four. The values are in `SIGNING-KEY-INFO.txt` from
   the separate signing-key download:

   | Secret name | Value |
   |---|---|
   | `KEYSTORE_BASE64` | the entire contents of `spendchat-release.jks.base64.txt` (one long line) |
   | `KEYSTORE_PASSWORD` | the password from SIGNING-KEY-INFO.txt |
   | `KEY_PASSWORD` | the same password |
   | `KEY_ALIAS` | `spendchat` |

3. **Never commit the `.jks` file or the passwords.** `.gitignore` already blocks them.

### Every build

* Push to `main`, or open *Actions → Build SpendChat APK → Run workflow*.
* When it finishes (about 10–15 minutes), open the run and download the APK under **Artifacts**.
* For a release page: bump `version:` in `pubspec.yaml` (e.g. `1.0.1+1`), then push a tag
  `v1.0.1`. The APK is attached to a GitHub Release automatically.

### Installing updates over the old app

Android installs an update over the existing app, keeping all your data, only when **all three**
of these hold:

1. **Same package name:** `com.spendchatapp.spendchat`. Don't change `--org` or `--project-name`.
2. **Same signing key:** every CI build uses your keystore from the secrets.
3. **Higher build number:** the workflow uses the run number (`+1`, `+2`, …), so this happens automatically.

**Back up the keystore and password somewhere safe** (password manager, a second drive). If they are
lost, future APKs can't update the installed app. You would have to uninstall, which deletes
on-device data unless you made an in-app backup first.

## 1b. Build locally (optional)

Requires Flutter **3.38 or newer**.

```bash
flutter create --org com.spendchatapp --project-name spendchat --platforms android,ios .
dart run tool/setup.dart          # permissions, icons, app name, signing hook
# optional release signing: copy the keystore to android/app/upload-keystore.jks and create
# android/key.properties with storePassword, keyPassword, keyAlias=spendchat, storeFile=upload-keystore.jks
flutter pub get
flutter test
flutter build apk --release
```

Without `android/key.properties`, local release builds are signed with the debug key and
**cannot** update an app installed from a GitHub build.

---

## 1c. Branding

* App name under the icon: **SpendChat**. Android package / ID: `com.spendchatapp.spendchat`.
* Icon: blue (#2563EB) rounded square, white chat bubble, blue ₹. `branding/` holds every size:
  Android launcher, round, adaptive foreground, Android 13 themed (monochrome), white notification
  icon, iOS AppIcon set, and a 512 px Play Store icon. `tool/setup.dart` copies them into the
  platform folders.

---

## 2. Feature map

| Spec item | Where |
|---|---|
| Chat-style quick entry (home) | `presentation/screens/quick_entry/` + `domain/services/quick_entry_parser.dart` |
| Amount / category / income-expense / date detection | `quick_entry_parser.dart`, `date_extractor.dart`, `number_words.dart`, `category_matcher.dart` |
| Voice entry (device speech recognition) | `services/voice_service.dart`, `quick_entry/voice_sheet.dart` |
| Android SMS detection → notification with Save / Edit / Ignore | `android/.../SmsReceiver.kt`, `SmsNotifier.kt`, `SmsStore.kt`, `MainActivity.kt`, `services/sms_platform_service.dart`, `domain/services/sms_parser.dart`, `screens/sms/` |
| Manual entry form | `screens/transactions/transaction_form_screen.dart` |
| Payment methods (Cash, Bank, UPI, Credit, Debit) | `domain/entities/payment_method.dart` |
| Credit card manager, utilization, bill tracking | `screens/cards/`, `domain/services/finance_math.dart` (`CardCalculator`) |
| Card SMS → automatic card match by last 4 digits | `SmsController.draftFor` in `presentation/providers/controllers.dart` |
| Reminders 7 / 3 / 1 days before due dates | `services/automation_service.dart` → `scheduleBillReminders` |
| EMI tracking with automatic monthly decrement | `screens/emi/`, `AutomationService.runDueJobs` |
| Dashboard | `screens/dashboard/` + `dashboardProvider` |
| Transactions: search, filter, edit, delete, undo | `screens/transactions/` |
| Monthly budgets with 80% / 100% warnings | `screens/budgets/`, `AutomationService.checkBudgets` |
| Savings goals | `screens/goals/` |
| Reports & analytics (monthly, annual, income, expense, category, card) | `screens/reports/`, `domain/services/reports_engine.dart`, `widgets/charts.dart` |
| Missed-expense evening reminder | `AutomationService.scheduleMissedExpenseReminders` |
| Smart category learning (local) | `LearningRepository` + `CategoryMatcher`; manage in Settings › Learned categories |
| Recurring transactions (daily / weekly / monthly / yearly) | `screens/recurring/`, `AutomationService.runDueJobs` |
| Upcoming bills tracker | `screens/bills/`, `UpcomingCalculator` |
| Backup & restore (local JSON) | `services/backup_service.dart` |
| CSV + Excel export | `services/export_service.dart` (CSV with BOM, SpreadsheetML `.xls`) |
| PIN, fingerprint, face unlock | `services/auth_service.dart`, `screens/security/` |
| Light / dark theme, Material 3, brand colours | `core/theme/` |
| Ads / premium scaffolding (disabled) | `core/monetization/monetization.dart` |

---

## 3. Architecture

Clean Architecture with three layers. Dependencies point inward:

```
presentation  ──►  domain  ◄──  data
 (Flutter UI,      (entities,     (SQLite, mappers,
  Riverpod)         use-case       repository
                    logic,         implementations)
                    repository
                    interfaces)
services/  = platform adapters (notifications, SMS channel, speech, auth, files)
```

* **Domain is pure Dart.** Parsers, report maths and card calculations have no Flutter imports,
  so they are fast to unit-test.
* **Repository pattern.** Interfaces live in `domain/repositories/repositories.dart`. SQLite
  implementations live in `data/repositories/`.
* **Riverpod 3.** Every read model is a `FutureProvider` that watches `dataVersionProvider`.
  Any write bumps that version, which refreshes lists, totals and charts everywhere at once.
  Writes go through small controller classes (`presentation/providers/controllers.dart`).
* **Every plugin is wrapped.** Each third-party package (notifications, speech, local_auth,
  file_picker, share_plus) is used through one service file. A plugin API change therefore
  means fixing one file.

```
lib/
├── main.dart                     # opens DB, loads settings, ProviderScope
├── app.dart                      # MaterialApp, lifecycle, lock, notification routing
├── core/
│   ├── errors/                   # AppException + friendly messages
│   ├── monetization/             # AdService / PremiumService (disabled)
│   ├── theme/                    # colours, M3 light/dark theme
│   └── utils/                    # Money (minor units, ₹1,00,000), dates
├── domain/
│   ├── entities/                 # TransactionEntry, CreditCard, Emi, Bill, Budget…
│   ├── repositories/             # interfaces
│   └── services/                 # parsers, CategoryMatcher, ReportsEngine, CardCalculator…
├── data/
│   ├── database/                 # schema + migrations, AppDatabase
│   ├── models/                   # row <-> entity mappers
│   └── repositories/             # SQLite implementations
├── services/                     # notifications, SMS channel, voice, auth, backup, export, automation
└── presentation/
    ├── providers/                # Riverpod providers & controllers
    ├── widgets/                  # shared widgets, charts
    └── screens/                  # one folder per feature
android/app/src/main/kotlin/com/spendchatapp/spendchat/   # native SMS receiver
tool/setup.dart                   # patches generated platform files
test/                             # unit tests (domain, core, data)
```

---

## 4. Database schema (SQLite, v1)

Money is stored as **INTEGER minor units** (paise), so there are no floating-point errors.
Dates are stored as epoch milliseconds.

| Table | Purpose / key columns |
|---|---|
| `transactions` | type, amount_minor, category, note, merchant, date, payment_method, card_id → credit_cards, source, recurring_id, emi_id, deleted_at (soft delete for undo) |
| `credit_cards` | nickname, bank, last4, credit_limit_minor, statement_day, due_day, opening_outstanding_minor, minimum_due_minor, archived |
| `emis` | name, kind, monthly_minor, total_months, remaining_months, next_due_date, anchor_day, card_id, auto_record, active |
| `recurring_rules` | title, type, amount, category, payment_method, card_id, frequency, next_run, anchor_day, auto_add, active |
| `bills` | name, kind, amount_minor, next_due_date, frequency, anchor_day, remind, active |
| `budgets` | category (`__overall__` = monthly limit), limit_minor |
| `savings_goals`, `goal_contributions` | target, saved, target date; contribution history |
| `merchant_rules` | keyword → category, hits (local learning) |
| `detected_sms` | hash (unique), sender, body, parsed amount/type/merchant/card, status pending/saved/ignored |
| `chat_messages` | quick-entry history linked to transaction_id |
| `settings` | key/value preferences |

Migrations: add statements to `Schema.migrations[newVersion]` and bump `Schema.version`.

### Money rules

* **Balance** = opening balance + all income − all expenses *not* paid by credit card.
* **Card purchases** count as spending when they happen, and they raise card outstanding.
* **Card bill payment** = category *Credit Card Bill* + the card it pays. It lowers your balance
  and the card outstanding, but it is **excluded from expense totals** so spending isn't counted
  twice.
* **Minimum due** = the statement value if you entered one; otherwise 5% of outstanding, at
  least ₹200, and never more than the outstanding balance.

---

## 5. Platform notes (please read)

### Android SMS detection

* A native `BroadcastReceiver` keeps only transaction-looking SMS (amount + debit/credit verb,
  no OTP or promo). It queues them on the device and posts **"Transaction Detected"** with
  Save / Edit / Ignore. Save and Edit open the app. Ignore works from the notification itself.
  **Nothing is saved without a tap.**
* Opening the app imports the queue. Settings › *Scan inbox* can also import the last 30 days.
* **Google Play policy:** `READ_SMS` / `RECEIVE_SMS` are restricted permissions. Budget-tracking
  apps fall under the *"SMS-based money management"* exception. You must submit the Permissions
  Declaration Form in Play Console, and Play has to review and approve it. Sideloaded or other-store builds
  are unaffected. If you can't get approval, delete the two SMS permissions and the `SmsReceiver`
  entry from the manifest. The rest of the app keeps working, and the SMS settings simply stay off.

### iOS

* iOS does not let apps read SMS. The SMS section is hidden there. Quick entry, voice, and
  everything else work the same.
* Voice uses Apple's speech recogniser. It may use Apple's servers unless the device has
  on-device dictation. Android behaves the same way with Google's recogniser. The *Prefer offline
  voice recognition* setting requests the on-device model.

### Background work

There is no backend or background service. Recurring transactions and EMIs are processed when the
app opens or resumes, including catch-up for missed days. Reminders are pre-scheduled local
notifications (inexact alarms), so no exact-alarm permission is needed.

### Theme on Android 8 and older

`local_auth` needs `FlutterFragmentActivity`, which this project already uses. Very old Android
versions may also want an AppCompat launch theme. See the local_auth README if biometric prompts
fail there.

---

## 6. Monetization (off by default)

`core/monetization/monetization.dart` defines `AdService`, `PremiumService` and `FeatureFlags`.
The defaults are `DisabledAdService` and `FreePremiumService`, and the dashboard has an
`AdBannerSlot` that renders nothing. To add AdMob later:

1. add `google_mobile_ads` and the App IDs,
2. implement `AdService`,
3. override `adServiceProvider`,
4. set `FeatureFlags.adsEnabled = true`.

---

## 7. Tests

```bash
flutter test
```

* `test/domain/quick_entry_parser_test.dart`: spec examples, voice sentences, dates, cards, learning
* `test/domain/sms_parser_test.dart`: card, UPI and account SMS; OTP, promo and failure rejection
* `test/domain/finance_math_test.dart`: card cycles, utilization, minimum due, schedules, upcoming
* `test/domain/reports_engine_test.dart`: summaries, categories, trends, card spend
* `test/core/money_and_dates_test.dart`: ₹ formatting, parsing, date maths, number words
* `test/data/repository_and_backup_test.dart`: SQLite repositories, backup round trip, CSV escaping

---

## 8. Verified package versions

The code targets these APIs (checked against pub.dev changelogs, December 2026):
`flutter_riverpod ^3.0.3`, `flutter_local_notifications ^19.5.0` (positional API; v20+
switched to named parameters), `local_auth ^3.0.0` (`biometricOnly` / `persistAcrossBackgrounding`),
`speech_to_text ^7` (`SpeechListenOptions`), `share_plus ^11` (`SharePlus.instance`),
`fl_chart ^1`, `sqflite ^2.4`.
If `flutter pub get` picks something incompatible, the fix is local to the matching service file.
