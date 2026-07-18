# 🍽️ MSDhaba — Flutter Complete Source Code

**Smart Billing for Smart Restaurants**

---

## 📁 Project Structure

```
msdhaba/
├── lib/
│   ├── main.dart                        # App entry point
│   ├── theme/
│   │   └── app_theme.dart               # Material 3 theme, colors, design tokens
│   ├── models/
│   │   └── models.dart                  # Data models + sample data
│   └── screens/
│       ├── splash_screen.dart           # Module 1: Animated splash
│       ├── login_screen.dart            # Module 1: Login with dark mode toggle
│       ├── main_shell.dart              # Bottom nav shell (IndexedStack)
│       ├── dashboard_screen.dart        # Module 2: KPI dashboard
│       ├── create_bill_screen.dart      # Module 3: POS billing workspace ⭐
│       ├── menu_management_screen.dart  # Module 4: Menu CRUD
│       ├── order_history_screen.dart    # Module 4: Order history + receipts
│       ├── reports_screen.dart          # Module 5: Bar charts + analytics
│       ├── inventory_screen.dart        # Module 5: Low-stock alerts
│       ├── customer_screen.dart         # Module 5: CRM profiles
│       └── settings_screen.dart        # Module 5: Grouped settings
└── pubspec.yaml
```

---

## 🚀 Setup Instructions

### Prerequisites
- Flutter SDK 3.x+
- Dart SDK 3.0+
- Android Studio / VS Code with Flutter plugin

### Steps

```bash
# 1. Copy the msdhaba/ folder to your workspace

# 2. Install dependencies
cd msdhaba
flutter pub get

# 3. Run on device/emulator
flutter run

# 4. For release build
flutter build apk --release          # Android
flutter build ios --release           # iOS
flutter build web                     # Web
```

---

## 🎨 Design System

| Token | Value | Usage |
|-------|-------|-------|
| `primaryOrange` | `#FF6B00` | Primary actions, highlights |
| `darkGray` | `#2D2D2D` | Text, nav bar |
| `accentGreen` | `#4CAF50` | Paid status, success |
| `lightOrange` | `#FFF3E0` | Tinted backgrounds |
| `errorRed` | `#E53935` | Low stock, cancelled |
| Border radius | `12px` | Cards, buttons, inputs |

---

## 📱 Screen Summary

### 1. Splash Screen (`splash_screen.dart`)
- Animated logo with elastic scale transition
- App name, tagline, linear progress indicator
- Auto-navigates to Login after 3 seconds

### 2. Login Screen (`login_screen.dart`)
- Email/phone + password fields with visibility toggle
- Remember me checkbox, Forgot Password link
- Dark mode toggle at bottom
- Navigates to MainShell on login

### 3. Dashboard (`dashboard_screen.dart`)
- 2×2 KPI grid (Sales, Orders, Pending, Revenue)
- 4-column Quick Actions grid
- Recent activity list with status badges
- Floating profile bar

### 4. Create Bill / POS (`create_bill_screen.dart`) ⭐
- **Tablet**: True 60/40 split-screen layout
- **Mobile**: Stacked with bottom cart sheet
- Category chips filter + item search
- Food grid with cart quantity badges
- Cart with `[-] qty [+]` steppers
- Totals card with live discount input
- Cash/Card/UPI payment selector
- Bill generation modal with print action

### 5. Menu Management (`menu_management_screen.dart`)
- Toggle between list and grid view
- Availability switch per item
- Add/Edit dialog, Delete confirmation
- Category filter chips + search

### 6. Order History (`order_history_screen.dart`)
- Searchable order list with status badges
- Tap to open receipt preview modal
- Revenue summary bar
- Filter by Paid/Pending/Cancelled

### 7. Reports (`reports_screen.dart`)
- Daily/Weekly/Monthly tab controller
- Animated bar chart (pure Flutter, no external charts library)
- Top 5 best-selling items with progress bars

### 8. Inventory (`inventory_screen.dart`)
- Sticky warning banner for low stock items
- Stock level progress bars
- Red border cards for low-stock items
- Adequate/Low Stock status badges

### 9. Customers (`customer_screen.dart`)
- CRM profile cards sorted by total spent
- Crown badge for top customer
- Loyalty points & visit count display
- Tap for customer detail modal

### 10. Settings (`settings_screen.dart`)
- Business Details (Hotel name, GSTIN, phone)
- Hardware (Bluetooth printer + printer selector)
- Tax Configuration (GST rate)
- App Customization (Dark mode, sound, backup)
- Save + Logout actions

---

## 🔧 Customization

### Change brand colors
Edit `lib/theme/app_theme.dart`:
```dart
static const primaryOrange = Color(0xFFFF6B00); // Your brand color
```

### Add real data / backend
Replace `SampleData` in `lib/models/models.dart` with API calls. Consider packages:
- `dio` or `http` for REST APIs
- `provider` / `riverpod` for state management
- `sqflite` for local database
- `hive` for fast NoSQL local storage

### Enable real printing
Add `esc_pos_bluetooth` or `blue_thermal_printer` package for Bluetooth receipt printing.

---

## 📦 Dependencies (minimal, zero external chart library)

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.6
```

All charts are built with pure Flutter widgets (no `fl_chart` needed).

---

## ✅ Newly Implemented (this update)

- **Split Bill** — equal 2/3/4-way or fully custom splits, with per-share
  name, payment method, and paid/pending checkboxes. Available from both
  the Table Management action bar (when a bill is requested) and the
  Create Bill screen (split icon in the Bill Summary header). Settling
  creates one tagged `Order` per share (`splitLabel`, e.g. "Split 1/3") so
  Order History/Reports stay accurate, then frees the table/draft.
- **Real receipt printing** — `lib/services/receipt_service.dart` renders
  an 80mm-thermal-style PDF receipt and hands it to the native OS print
  pipeline via the `printing` package, which surfaces any Bluetooth/USB/
  network printer already paired with the device — no per-printer ESC/POS
  driver code required.
- **WhatsApp Bill** — sends a formatted text receipt via `wa.me` deep link
  (pre-fills the customer's saved phone number when available).
- **Share PDF** — drops the same receipt into the OS share sheet for email,
  Drive, or any other installed app.

New dependencies: `pdf`, `printing` (added to `pubspec.yaml`).
