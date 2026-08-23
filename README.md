# 🍽️ MSDhaba — Smart Hotel POS

A **Smart Hotel POS and Restaurant Management System** built using **Flutter, Dart, Firebase, Cloud Firestore**.

The application provides an integrated solution for restaurant staff, waiters, kitchen employees, and administrators to manage tables, menus, orders, billing, customers, reports, and QR-based customer ordering.

---

# 🚀 Overview

MSDhaba is designed to simplify restaurant operations by bringing major restaurant management activities into a single application.

The system includes:

* 🧾 POS Billing
* 🍽️ Table Management
* 📋 Menu Management
* 👨‍🍳 Kitchen Display System
* 📱 QR Menu & Ordering
* 📊 Reports & Analytics
* 👥 Customer Management
* 👨‍💼 User & Role Management
* 🧾 Receipt Generation
* 💳 Multiple Payment Methods

---

## ✨ Features

### 📊 Dashboard

✔ View sales and revenue information.

✔ Monitor order activity.

✔ Track pending orders.

✔ View recent activities.

✔ Access important restaurant operations through quick actions.

---

### 🧾 Smart POS Billing

✔ Create customer bills.

✔ Search and filter menu items.

✔ Browse items by category.

✔ Add items to cart.

✔ Increase or decrease quantities.

✔ Calculate totals automatically.

✔ Support multiple payment methods.

✔ Generate receipts.

✔ Print bills.

✔ Share PDF receipts.

✔ Send bills through WhatsApp.

---

### 🍽️ Table Management

✔ Manage restaurant tables.

✔ View table availability.

✔ Track occupied tables.

✔ Open and close table sessions.

✔ Assign customers to tables.

✔ Manage table capacity.

✔ Add new tables.

✔ Edit table details.

✔ Remove unused tables.

✔ Merge/split billing workflows.

✔ Track active orders for tables.

---

### 📱 QR Menu & Ordering

Customers can scan a table-specific QR code and access the restaurant menu.

Features include:

✔ QR code generation.

✔ Table-specific QR links.

✔ Customer-facing digital menu.

✔ Browse food items.

✔ View prices.

✔ Veg / non-veg indicators.

✔ Add items to order.

✔ Place orders directly from the QR menu.

✔ Real-time synchronization with restaurant staff.

---

### 👨‍🍳 Kitchen Display System

The Kitchen Display System helps kitchen staff monitor incoming orders.

✔ Receive new orders in real time.

✔ View ordered food items.

✔ Track kitchen status.

✔ Update order preparation status.

✔ Notify restaurant staff when orders are ready.

---

### 📋 Menu Management

✔ Add new menu items.

✔ Edit existing items.

✔ Delete menu items.

✔ Search menu items.

✔ Filter by category.

✔ Control item availability.

✔ Manage item prices.

✔ Upload food images.

✔ Display veg/non-veg indicators.

✔ Switch between list and grid views.

---

### 📊 Reports & Analytics

The system provides restaurant performance insights.

✔ Daily reports.

✔ Weekly reports.

✔ Monthly reports.

✔ Sales analysis.

✔ Revenue information.

✔ Best-selling item analysis.

✔ Visual charts and progress indicators.

---

### 👥 Customer Management

✔ Maintain customer profiles.

✔ Track customer visits.

✔ Track total spending.

✔ Identify top customers.

✔ View detailed customer information.

---

### 💳 Payment Methods

The POS supports multiple payment methods including:

* 💵 Cash
* 💳 Card
* 📱 UPI

The selected payment method is recorded with the order.

---

### 🧾 Receipt & Billing

The application supports digital receipt generation.

✔ Generate PDF receipts.

✔ Print receipts through the operating system print pipeline.

✔ Share receipts.

✔ WhatsApp bill sharing.

✔ Support split billing.

---

### ✂️ Split Bill

Bills can be divided between multiple customers.

Supported options include:

✔ Equal 2-way split.

✔ Equal 3-way split.

✔ Equal 4-way split.

✔ Custom split amounts.

✔ Individual payment methods.

✔ Paid/Pending tracking.

---

### 🗣️ Voice Ordering

The application includes speech-to-text functionality for voice-based order entry.

This allows restaurant staff to enter orders using voice input instead of manually typing every item.

---

### 🔔 Notifications

The application supports notifications for important restaurant events.

Notifications can be used for:

* New orders
* Kitchen updates
* Order status changes
* Customer feedback
* Restaurant activities

---

### 👤 Users & Roles

The system includes user and role management functionality.

Different restaurant users can be managed according to their responsibilities.

This helps separate operational access between restaurant staff and management.

---

### ⭐ Customer Feedback

The application includes a feedback system for collecting customer responses after their restaurant experience.

Feedback can be monitored as part of the restaurant management workflow.

---

## 🖥️ Application Modules

```text
🍽️ MSDhaba
│
├── 🔐 Authentication
│   ├── Splash Screen
│   ├── Login
│   └── Signup
│
├── 📊 Dashboard
│
├── 🧾 POS Billing
│
├── 🍽️ Table Management
│
├── 📋 Menu Management
│
├── 👨‍🍳 Kitchen Display
│
├── 📱 QR Menu
│
├── 👥 Customers
│
├── 📊 Reports
│
├── 🧾 Order History
│
├── ⭐ Feedback
│
├── 👤 Users & Roles
│
└── ⚙️ Settings
```

---

## 📂 Project Structure

```text
📦 msdhaba
┣ 📂 lib
┃ ┣ 📜 main.dart
┃ ┣ 📂 models
┃ ┣ 📂 screens
┃ ┃ ┣ 📜 splash_screen.dart
┃ ┃ ┣ 📜 login_screen.dart
┃ ┃ ┣ 📜 dashboard_screen.dart
┃ ┃ ┣ 📜 create_bill_screen.dart
┃ ┃ ┣ 📜 table_management_screen.dart
┃ ┃ ┣ 📜 menu_management_screen.dart
┃ ┃ ┣ 📜 kitchen_screen.dart
┃ ┃ ┣ 📜 qr_codes_screen.dart
┃ ┃ ┣ 📜 qr_menu_screen.dart
┃ ┃ ┣ 📜 reports_screen.dart
┃ ┃ ┣ 📜 customer_screen.dart
┃ ┃ ┣ 📜 order_history_screen.dart
┃ ┃ ┣ 📜 feedback_screen.dart
┃ ┃ ┣ 📜 users_roles_screen.dart
┃ ┃ ┗ 📜 settings_screen.dart
┃ ┣ 📂 services
┃ ┣ 📂 theme
┃ └ 📂 utils
┣ 📂 android
┣ 📂 assets
┣ 📜 pubspec.yaml
┗ 📜 README.md
```

---

## ⚡ Getting Started

### 1️⃣ Clone the Repository

```bash
git clone <YOUR_GITHUB_REPOSITORY_URL>
cd msdhaba
```

### 2️⃣ Install Dependencies

```bash
flutter pub get
```

### 3️⃣ Run the Application

```bash
flutter run
```

---

## 🌐 Run on Web

```bash
flutter run -d chrome
```

The project also includes web URL routing so QR menu links can use clean paths such as:

```text
/menu/T1
```

instead of hash-based URLs.

---

## 📱 Build Android APK

```bash
flutter build apk --release
```

---

## 🌐 Build Web

```bash
flutter build web
```

---

## 🔥 Firebase Integration

The application uses Firebase for real-time restaurant data management.

### Firebase Services

* Firebase Authentication
* Cloud Firestore
* Firebase Messaging

Firestore is used to synchronize information such as:

✔ Tables

✔ Orders

✔ Menu items

✔ Restaurant data

✔ Customer information

✔ Kitchen order status

This enables different devices such as POS terminals, kitchen screens, and customer QR menus to work with synchronized data.

---

## 📱 Real-Time QR Ordering

One of the key features of the system is the integration between the:

```text
Customer QR Menu
        ↓
      Order
        ↓
   Firestore
        ↓
Kitchen Display
        ↓
Restaurant Staff
        ↓
     Billing
```

This allows customer orders placed through a table QR code to appear in the restaurant's system in real time.

---

## 🎨 Design System

The application uses a modern restaurant-oriented UI design.

| Token          | Value     | Usage              |
| -------------- | --------- | ------------------ |
| Primary Orange | `#FF6B00` | Primary actions    |
| Accent Green   | `#4CAF50` | Success / Paid     |
| Error Red      | `#E53935` | Errors / Low Stock |
| Primary Blue   | `#2196F3` | Information        |
| Amber          | `#FFC107` | Warnings           |
| Dark Gray      | `#2D2D2D` | Text               |
| Light Gray     | `#F5F5F5` | Background         |

The application also supports **light and dark themes**.

---

## 🛠️ Tech Stack

**Frontend:** Flutter, Dart

**Backend:** Firebase

**Database:** Cloud Firestore

**Authentication:** Firebase Authentication

**Notifications:** Firebase Cloud Messaging

**State / Local Storage:** Shared Preferences

**QR Code:** QR Flutter

**Charts:** FL Chart

**Voice:** Speech-to-Text

**PDF:** PDF & Printing

**Audio:** Audio Players

**Images:** Image Picker

**Web:** Flutter Web

---

## 🚀 Future Enhancements

Potential future improvements include:

✅ Advanced sales forecasting.

✅ AI-based menu recommendations.

✅ Customer purchase prediction.

✅ Automated inventory forecasting.

✅ Advanced restaurant analytics.

✅ Loyalty and rewards management.

✅ Integration with additional payment gateways.

✅ Advanced kitchen performance analytics.

✅ Cloud-based multi-branch restaurant management.

---

## 📜 License

This project is open-source under the MIT License.
Check the LICENSE file for more details.

---

## 📌 GitHub Upload

After adding this README:

```bash
git add README.md
git commit -m "Updated README documentation"
git push origin main
```