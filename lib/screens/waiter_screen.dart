import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/table_service.dart';
import '../services/notification_service.dart';
import 'voice_order_dialog.dart';

// ─── Waiter-call notifications sheet ────────────────────────────────────────
// A guest tapping "Call Waiter" on the QR menu (see TableService.callWaiter)
// raises this same shared notification the Dashboard bell shows — this is
// just the waiter-facing view of it, filtered to calls only (no bill/kitchen
// noise) so a waiter on the floor sees exactly what needs a response.
void _showWaiterCallsSheet(BuildContext context) {
  NotificationService.instance.markAllRead();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      builder: (_, controller) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Icon(Icons.front_hand_outlined, color: AppColors.primaryBlue),
                SizedBox(width: 8),
                Text(
                  'Waiter Calls',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ValueListenableBuilder<List<AppNotification>>(
              valueListenable: NotificationService.instance.notifications,
              builder: (_, all, __) {
                final calls = all
                    .where(
                        (n) => n.category == AppNotificationCategory.waiterCall)
                    .toList();
                if (calls.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No calls right now',
                        style: TextStyle(color: AppColors.mediumGray),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  controller: controller,
                  itemCount: calls.length,
                  itemBuilder: (_, i) {
                    final n = calls[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: n.color.withOpacity(0.15),
                        child: Icon(n.icon, color: n.color, size: 20),
                      ),
                      title: Text(
                        n.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        n.sub,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.mediumGray,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

// ─── Status helpers (kept consistent with Table Management) ────────────────
Color _statusColor(TableStatus s) {
  switch (s) {
    case TableStatus.empty:
      return AppColors.accentGreen;
    case TableStatus.ordered:
      return AppColors.amber;
    case TableStatus.preparing:
      return AppColors.primaryOrange;
    case TableStatus.occupied:
      return AppColors.errorRed;
    case TableStatus.billRequested:
      return AppColors.primaryBlue;
  }
}

String _statusLabel(TableStatus s) {
  switch (s) {
    case TableStatus.empty:
      return 'Empty';
    case TableStatus.ordered:
      return 'Ordered';
    case TableStatus.preparing:
      return 'Preparing';
    case TableStatus.occupied:
      return 'Occupied';
    case TableStatus.billRequested:
      return 'Bill Requested';
  }
}

/// Waiter-facing app: shows the tables assigned to the logged-in waiter,
/// a live feed of pending (not-yet-served) orders, and a history of
/// orders this waiter has completed serving today. From here a waiter can
/// claim tables, add/remove items, leave special notes, dictate an order
/// by voice, and send straight to the kitchen.
class WaiterScreen extends StatefulWidget {
  const WaiterScreen({super.key});

  @override
  State<WaiterScreen> createState() => _WaiterScreenState();
}

class _WaiterScreenState extends State<WaiterScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _waiterName = '';
  bool _loadingName = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadWaiterName();
  }

  Future<void> _loadWaiterName() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _waiterName = prefs.getString('waiter_name') ?? '';
      _loadingName = false;
    });
  }

  Future<void> _saveWaiterName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('waiter_name', name);
    setState(() => _waiterName = name);
  }

  Future<void> _promptForName() async {
    final controller = TextEditingController(text: _waiterName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Waiter Login'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Your name',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryOrange),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await _saveWaiterName(name);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingName) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_waiterName.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Waiter App')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.badge_outlined,
                    size: 56, color: AppColors.mediumGray),
                const SizedBox(height: 16),
                Text('Sign in to see your tables',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppDynamic.textPrimary(context))),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _promptForName,
                  icon: const Icon(Icons.login),
                  label: const Text('Enter Name'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryOrange),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppDynamic.background(context),
      appBar: AppBar(
        title: Text('Hi, $_waiterName',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
        actions: [
          Builder(
            builder: (innerContext) =>
                ValueListenableBuilder<List<AppNotification>>(
              valueListenable: NotificationService.instance.notifications,
              builder: (_, notifs, __) {
                final hasUnreadCall = notifs.any((n) =>
                    n.category == AppNotificationCategory.waiterCall &&
                    !n.isRead);
                return Stack(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.front_hand_outlined),
                      tooltip: 'Waiter calls',
                      onPressed: () => _showWaiterCallsSheet(innerContext),
                    ),
                    if (hasUnreadCall)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.switch_account_outlined),
            tooltip: 'Switch waiter',
            onPressed: _promptForName,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primaryOrange,
          unselectedLabelColor: AppColors.mediumGray,
          indicatorColor: AppColors.primaryOrange,
          tabs: const [
            Tab(text: 'My Tables'),
            Tab(text: 'Pending'),
            Tab(text: 'Completed'),
          ],
        ),
      ),
      body: ValueListenableBuilder<List<RestaurantTable>>(
        valueListenable: TableService.instance.tables,
        builder: (context, tables, _) {
          final myTables =
              tables.where((t) => t.waiterName == _waiterName).toList();
          final pending = myTables
              .where((t) =>
                  t.status == TableStatus.ordered ||
                  t.status == TableStatus.preparing)
              .toList();
          final completed = myTables
              .where((t) =>
                  t.kitchenStatus == KitchenStatus.served ||
                  t.status == TableStatus.billRequested)
              .toList();
          final unclaimed = tables
              .where(
                  (t) => t.waiterName == null && t.status != TableStatus.empty)
              .toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _MyTablesTab(
                myTables: myTables,
                unclaimed: unclaimed,
                waiterName: _waiterName,
              ),
              _OrderListTab(
                tables: pending,
                emptyText: 'No pending orders right now.',
                emptyIcon: Icons.hourglass_empty,
              ),
              _OrderListTab(
                tables: completed,
                emptyText: 'Nothing served yet today.',
                emptyIcon: Icons.check_circle_outline,
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─── My Tables tab ───────────────────────────────────────────────────────
class _MyTablesTab extends StatelessWidget {
  final List<RestaurantTable> myTables;
  final List<RestaurantTable> unclaimed;
  final String waiterName;

  const _MyTablesTab({
    required this.myTables,
    required this.unclaimed,
    required this.waiterName,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        Text('Assigned to you (${myTables.length})',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        const SizedBox(height: 10),
        if (myTables.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('No tables assigned yet — claim one below.',
                style: TextStyle(color: AppDynamic.textSecondary(context))),
          )
        else
          ...myTables.map((t) => _TableTile(table: t, waiterName: waiterName)),
        const SizedBox(height: 24),
        if (unclaimed.isNotEmpty) ...[
          Text('Unclaimed active tables',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppDynamic.textPrimary(context))),
          const SizedBox(height: 10),
          ...unclaimed.map((t) => _TableTile(table: t, waiterName: waiterName)),
        ],
      ],
    );
  }
}

class _TableTile extends StatelessWidget {
  final RestaurantTable table;
  final String waiterName;

  const _TableTile({required this.table, required this.waiterName});

  @override
  Widget build(BuildContext context) {
    final mine = table.waiterName == waiterName;
    // A tile is tappable whenever the waiter owns the table OR the table has
    // an active order (so any waiter can view/act on unclaimed tables too).
    // Previously onTap was null for unclaimed tiles, making "Assigned to you"
    // rows completely unresponsive if waiterName comparison ever missed.
    final tappable = mine || table.status != TableStatus.empty;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: _statusColor(table.status).withOpacity(0.15),
          child:
              Icon(Icons.table_restaurant, color: _statusColor(table.status)),
        ),
        title: Text(table.name,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
            '${_statusLabel(table.status)} · ${table.itemCount} item(s) · ₹${table.grandTotal.toStringAsFixed(0)}'),
        trailing: mine
            ? const Icon(Icons.chevron_right)
            : OutlinedButton(
                onPressed: () {
                  // Deferred: assignWaiter() notifies TableService.instance
                  // .tables, which rebuilds the ValueListenableBuilder that
                  // wraps this whole tab (moving this table out of
                  // "Unclaimed" and into "Assigned to you"). Doing that
                  // synchronously inside the tap handler restructures the
                  // list this very tile lives in while the tap's hit-test
                  // is still resolving, which is what threw the "Cannot hit
                  // test a render box with no size" errors on this screen.
                  // Running it on the next frame lets the gesture finish
                  // first.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    TableService.instance.assignWaiter(table.id, waiterName);
                  });
                },
                child: const Text('Claim'),
              ),
        onTap: tappable ? () => showWaiterOrderSheet(context, table) : null,
      ),
    );
  }
}

// ─── Pending / Completed tabs ────────────────────────────────────────────
class _OrderListTab extends StatelessWidget {
  final List<RestaurantTable> tables;
  final String emptyText;
  final IconData emptyIcon;

  const _OrderListTab({
    required this.tables,
    required this.emptyText,
    required this.emptyIcon,
  });

  @override
  Widget build(BuildContext context) {
    if (tables.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(emptyIcon, size: 48, color: AppColors.mediumGray),
            const SizedBox(height: 12),
            Text(emptyText,
                style: const TextStyle(color: AppColors.mediumGray)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      itemCount: tables.length,
      itemBuilder: (_, i) {
        final t = tables[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ListTile(
            onTap: () => showWaiterOrderSheet(context, t),
            leading: CircleAvatar(
              backgroundColor: _statusColor(t.status).withOpacity(0.15),
              child: Icon(Icons.receipt_long, color: _statusColor(t.status)),
            ),
            title: Text(t.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
                '${t.itemCount} item(s) · ₹${t.grandTotal.toStringAsFixed(0)} · ${_statusLabel(t.status)}'),
            trailing: const Icon(Icons.chevron_right),
          ),
        );
      },
    );
  }
}

// ─── Per-table order editor sheet ────────────────────────────────────────
void showWaiterOrderSheet(BuildContext context, RestaurantTable table) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (ctx, controller) => _WaiterOrderEditor(
        table: table,
        scrollController: controller,
      ),
    ),
  );
}

class _WaiterOrderEditor extends StatefulWidget {
  final RestaurantTable table;
  final ScrollController scrollController;

  const _WaiterOrderEditor({
    required this.table,
    required this.scrollController,
  });

  @override
  State<_WaiterOrderEditor> createState() => _WaiterOrderEditorState();
}

class _WaiterOrderEditorState extends State<_WaiterOrderEditor> {
  String _category = 'All';
  String _search = '';

  static const _instructionPresets = [
    'Extra Gravy',
    'Less Spice',
    'Extra Spicy',
    'No Onion',
  ];

  List<MenuItem> get _filteredMenu => SampleData.menuItems.where((m) {
        final matchCat = _category == 'All' || m.category == _category;
        final matchSearch =
            m.name.toLowerCase().contains(_search.toLowerCase());
        return matchCat && matchSearch && m.isAvailable;
      }).toList();

  Future<void> _openVoiceOrder() async {
    final matched = await showVoiceOrderDialog(context);
    if (matched == null || matched.isEmpty) return;
    for (final item in matched) {
      TableService.instance.addItem(widget.table.id, item);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${matched.length} item(s) added by voice'),
          backgroundColor: AppColors.accentGreen,
        ),
      );
    }
  }

  void _addNote(int cartIndex, String note) {
    TableService.instance.updateNote(widget.table.id, cartIndex, note);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RestaurantTable>>(
      valueListenable: TableService.instance.tables,
      builder: (context, tables, _) {
        final table = tables.firstWhere((t) => t.id == widget.table.id,
            orElse: () => widget.table);

        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.mediumGray.withOpacity(0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${table.name} · Order',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppDynamic.textPrimary(context))),
                  ),
                  IconButton(
                    icon: const Icon(Icons.mic, color: AppColors.primaryOrange),
                    tooltip: 'Voice order',
                    onPressed: _openVoiceOrder,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  // ── Already-served items (locked, summary only) ──────
                  if (table.servedItems.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.only(top: 4, bottom: 4),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline,
                              size: 14, color: AppColors.accentGreen),
                          SizedBox(width: 6),
                          Text('SERVED',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.1,
                                  color: AppColors.accentGreen)),
                        ],
                      ),
                    ),
                    for (final c in table.servedItems)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Text(c.item.emoji,
                            style: const TextStyle(fontSize: 20)),
                        title: Text(c.item.name,
                            style: const TextStyle(fontSize: 13)),
                        trailing: Chip(
                          label: Text('× ${c.quantity}',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.bold)),
                          backgroundColor:
                              AppColors.accentGreen.withValues(alpha: 0.12),
                          side: const BorderSide(
                              color: AppColors.accentGreen, width: 0.8),
                        ),
                      ),
                    const Divider(height: 16),
                  ],
                  // ── Pending / new-round cart items (editable) ────────
                  if (table.servedItems.isNotEmpty && table.cart.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 2, bottom: 4),
                      child: Row(
                        children: [
                          Icon(Icons.add_shopping_cart_outlined,
                              size: 14, color: AppColors.amber),
                          SizedBox(width: 6),
                          Text('NEW ROUND',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.1,
                                  color: AppColors.amber)),
                        ],
                      ),
                    ),
                  if (table.cart.isEmpty && table.servedItems.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text('No items yet — add from the menu below.',
                            style: TextStyle(color: AppColors.mediumGray)),
                      ),
                    )
                  else
                    for (var i = 0; i < table.cart.length; i++)
                      _CartLine(
                        cartItem: table.cart[i],
                        onIncrement: () =>
                            TableService.instance.updateQty(table.id, i, 1),
                        onDecrement: () =>
                            TableService.instance.updateQty(table.id, i, -1),
                        onRemove: () =>
                            TableService.instance.removeItem(table.id, i),
                        onNote: (note) => _addNote(i, note),
                        presets: _instructionPresets,
                      ),
                  const Divider(height: 24),
                  Text('Add Items',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppDynamic.textPrimary(context))),
                  const SizedBox(height: 8),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Search food...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: AppDynamic.inputFill(context),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none),
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final cat in [
                          'All',
                          ...{for (final m in SampleData.menuItems) m.category}
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat,
                                  style: const TextStyle(fontSize: 11)),
                              selected: _category == cat,
                              selectedColor: AppColors.primaryOrange,
                              labelStyle: TextStyle(
                                  color: _category == cat
                                      ? Colors.white
                                      : AppDynamic.textPrimary(context)),
                              onSelected: (_) =>
                                  setState(() => _category = cat),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in _filteredMenu)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Text(item.emoji,
                          style: const TextStyle(fontSize: 26)),
                      title: Text(item.name,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('₹${item.price.toStringAsFixed(0)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: AppColors.primaryOrange),
                        onPressed: () =>
                            TableService.instance.addItem(table.id, item),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${table.itemCount} item(s) · ₹${table.grandTotal.toStringAsFixed(0)}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppDynamic.textPrimary(context)),
                      ),
                    ),
                    // Wrapped in Flexible: a Row hands non-flex children
                    // (like this button) unbounded width to measure their
                    // natural size, which threw "BoxConstraints forces an
                    // infinite width" here on narrow viewports — same cause
                    // and same fix as the Settle & Close Bill button in
                    // split_bill_dialog.dart. Flexible forces a genuinely
                    // bounded max width instead.
                    Flexible(
                      child: FilledButton.icon(
                        onPressed: table.cart.isEmpty
                            ? null
                            : () {
                                // Pop the sheet BEFORE mutating table state.
                                // sendToKitchen() notifies TableService
                                // .instance.tables, which rebuilds both this
                                // sheet's own ValueListenableBuilder and
                                // WaiterScreen's underneath it while the sheet
                                // route was still open/mid-pop — the same
                                // "Cannot hit test a render box with no size"
                                // race as the Split Bill dialog had. Popping
                                // first, then mutating on the next frame,
                                // avoids it.
                                Navigator.pop(context);
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  TableService.instance
                                      .sendToKitchen(table.id);
                                });
                              },
                        icon: const Icon(Icons.send),
                        label: Text(
                          table.servedItems.isEmpty
                              ? 'Send to Kitchen'
                              : 'Send Add-on',
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accentGreen),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CartLine extends StatelessWidget {
  final CartItem cartItem;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;
  final ValueChanged<String> onNote;
  final List<String> presets;

  const _CartLine({
    required this.cartItem,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    required this.onNote,
    required this.presets,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(cartItem.item.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(cartItem.item.name,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 20),
                  onPressed: onDecrement,
                ),
                Text('${cartItem.quantity}'),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline,
                      size: 20, color: AppColors.primaryOrange),
                  onPressed: onIncrement,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 20, color: AppColors.errorRed),
                  onPressed: onRemove,
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final p in presets)
                  ChoiceChip(
                    label: Text(p, style: const TextStyle(fontSize: 10)),
                    selected: cartItem.notes == p,
                    visualDensity: VisualDensity.compact,
                    onSelected: (sel) => onNote(sel ? p : ''),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
