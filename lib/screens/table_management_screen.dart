import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/table_service.dart';
import '../services/sound_service.dart';
import '../services/receipt_service.dart';
import '../services/settings_service.dart';
import '../services/auth_service.dart';
import '../services/category_service.dart';
import 'qr_codes_screen.dart';
import 'split_bill_dialog.dart';

// ─── Status helpers ──────────────────────────────────────────────────────────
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

// Picks black or white text so it stays readable against any status color —
// needed because e.g. amber (used for "Ordered") is light enough that the
// same amber text on its own pale tint was nearly invisible, especially at
// the small badge sizes used on the table grid.
Color _onStatusColor(Color bg) =>
    bg.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;

// For places that keep the pale tinted background (e.g. the banner at the
// top of the Order tab) rather than switching to a solid fill, light status
// colors like amber need to be darkened before use as text — the raw color
// on its own pale tint has poor contrast, especially for "Ordered".
Color _statusTextColor(Color base) {
  if (base.computeLuminance() <= 0.4) return base;
  final hsl = HSLColor.fromColor(base);
  return hsl.withLightness((hsl.lightness - 0.25).clamp(0.0, 1.0)).toColor();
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

// Label/color for one kitchen round's live status — used in the Order tab
// so staff can see, at a glance, exactly which stage each still-cooking
// round is at while editing it.
String _kitchenStatusLabel(KitchenStatus s) {
  switch (s) {
    case KitchenStatus.newOrder:
      return 'New';
    case KitchenStatus.preparing:
      return 'Preparing';
    case KitchenStatus.ready:
      return 'Ready';
    case KitchenStatus.served:
      return 'Served';
  }
}

Color _kitchenStatusColor(KitchenStatus s) {
  switch (s) {
    case KitchenStatus.newOrder:
      return AppColors.amber;
    case KitchenStatus.preparing:
      return AppColors.primaryOrange;
    case KitchenStatus.ready:
      return AppColors.accentGreen;
    case KitchenStatus.served:
      return AppColors.primaryBlue;
  }
}

// ─── Table Management Screen ────────────────────────────────────────────────
class TableManagementScreen extends StatefulWidget {
  const TableManagementScreen({super.key});

  @override
  State<TableManagementScreen> createState() => _TableManagementScreenState();
}

class _TableManagementScreenState extends State<TableManagementScreen> {
  TableStatus? _filter;

  bool get _isOwner =>
      AuthService.instance.currentUser.value?.role == AppRole.owner;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tables'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt_outlined),
            onPressed: () => _showFilterSheet(context),
            tooltip: 'Filter',
          ),
        ],
      ),
      floatingActionButton: _isOwner
          ? FloatingActionButton.extended(
              onPressed: () => _showAddTableDialog(context),
              backgroundColor: AppColors.primaryOrange,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Table',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            )
          : null,
      body: ValueListenableBuilder<List<RestaurantTable>>(
        valueListenable: TableService.instance.tables,
        builder: (context, tables, _) {
          final visible = _filter == null
              ? tables
              : tables.where((t) => t.status == _filter).toList();

          return Column(
            children: [
              _Legend(
                  activeFilter: _filter,
                  onTap: (s) {
                    setState(() => _filter = (_filter == s) ? null : s);
                  }),
              if (_isOwner)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          size: 14, color: AppDynamic.textSecondary(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Long-press a table to edit seats or remove it',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppDynamic.textSecondary(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: visible.isEmpty
                    ? const _EmptyState()
                    : GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.85,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, i) {
                          final t = visible[i];
                          return _TableTile(
                            table: t,
                            onTap: () => _openTable(context, t.id),
                            onLongPress: _isOwner
                                ? () => _showTableOptions(context, t)
                                : null,
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openTable(BuildContext context, String tableId) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TableDetailScreen(tableId: tableId)),
    );
  }

  // ── Owner/Admin: add / edit / remove tables ─────────────────────────────
  void _showAddTableDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final seatsCtrl = TextEditingController(text: '4');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add Table'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Table Name (optional)',
                hintText: 'e.g. Table 13 or Patio 1',
                prefixIcon: Icon(Icons.table_restaurant_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: seatsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Seats',
                prefixIcon: Icon(Icons.event_seat_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final seats = int.tryParse(seatsCtrl.text) ?? 4;
              Navigator.pop(ctx);
              await TableService.instance.addTable(
                name: nameCtrl.text,
                capacity: seats < 1 ? 1 : seats,
              );
            },
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryOrange),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showTableOptions(BuildContext context, RestaurantTable table) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit Name / Seats'),
              onTap: () {
                Navigator.pop(ctx);
                _showEditTableDialog(context, table);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline, color: AppColors.errorRed),
              title: const Text('Remove Table',
                  style: TextStyle(color: AppColors.errorRed)),
              onTap: () {
                Navigator.pop(ctx);
                _confirmRemoveTable(context, table);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showEditTableDialog(BuildContext context, RestaurantTable table) {
    final nameCtrl = TextEditingController(text: table.name);
    final seatsCtrl = TextEditingController(text: table.capacity.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Table'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Table Name',
                prefixIcon: Icon(Icons.table_restaurant_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: seatsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Seats',
                prefixIcon: Icon(Icons.event_seat_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final seats = int.tryParse(seatsCtrl.text) ?? table.capacity;
              Navigator.pop(ctx);
              await TableService.instance.updateTableDetails(
                table.id,
                name: nameCtrl.text,
                capacity: seats < 1 ? 1 : seats,
              );
            },
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryOrange),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmRemoveTable(BuildContext context, RestaurantTable table) {
    final canRemove = table.status == TableStatus.empty;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Table?'),
        content: Text(
          canRemove
              ? 'Remove "${table.name}" from the floor plan? This cannot be undone.'
              : '"${table.name}" currently has an active order and can\'t be removed. Please clear or bill the table first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(canRemove ? 'Cancel' : 'OK'),
          ),
          if (canRemove)
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await TableService.instance.removeTable(table.id);
              },
              style:
                  FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
              child: const Text('Remove'),
            ),
        ],
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in TableStatus.values)
              ListTile(
                leading: CircleAvatar(
                  radius: 8,
                  backgroundColor: _statusColor(s),
                ),
                title: Text(_statusLabel(s)),
                onTap: () {
                  setState(() => _filter = s);
                  Navigator.pop(ctx);
                },
              ),
            ListTile(
              leading: const Icon(Icons.clear),
              title: const Text('Show All'),
              onTap: () {
                setState(() => _filter = null);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final TableStatus? activeFilter;
  final ValueChanged<TableStatus> onTap;
  const _Legend({required this.activeFilter, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final s in TableStatus.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(
                  _statusLabel(s),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: activeFilter == s
                        ? Colors.white
                        : const Color(0xFF2D2D2D),
                  ),
                ),
                avatar: CircleAvatar(
                  backgroundColor: _statusColor(s),
                  radius: 6,
                ),
                selected: activeFilter == s,
                onSelected: (_) => onTap(s),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.table_restaurant_outlined,
              size: 56, color: AppDynamic.textSecondary(context)),
          const SizedBox(height: 12),
          Text('No tables match this filter',
              style: TextStyle(color: AppDynamic.textSecondary(context))),
        ],
      ),
    );
  }
}

class _TableTile extends StatelessWidget {
  final RestaurantTable table;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _TableTile(
      {required this.table, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(table.status);
    return Stack(
      children: [
        Positioned.fill(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            onLongPress: onLongPress,
            child: Container(
              decoration: BoxDecoration(
                color: AppDynamic.card(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color, width: 2),
              ),
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.table_restaurant, color: color, size: 30),
                  const SizedBox(height: 6),
                  Text(
                    table.name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppDynamic.textPrimary(context),
                    ),
                  ),
                  Text(
                    '${table.capacity} seats',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppDynamic.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _statusLabel(table.status),
                      style: TextStyle(
                          fontSize: 10,
                          color: _onStatusColor(color),
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (table.itemCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '₹${table.grandTotal.toStringAsFixed(0)} · ${table.itemCount} item(s)',
                        style: TextStyle(
                            fontSize: 10,
                            color: AppDynamic.textSecondary(context)),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Quick "Call Waiter" for this table without opening it — sits on
        // every table tile, regardless of status, matching the same
        // always-visible icon on the Table Detail app bar.
        Positioned(
          top: 2,
          right: 2,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                TableService.instance.callWaiter(table.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Waiter called for ${table.name}.'),
                    backgroundColor: AppColors.primaryBlue,
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.front_hand_outlined,
                    size: 16, color: AppColors.primaryBlue),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Table Detail Screen ─────────────────────────────────────────────────────
class TableDetailScreen extends StatefulWidget {
  final String tableId;
  const TableDetailScreen({super.key, required this.tableId});

  @override
  State<TableDetailScreen> createState() => _TableDetailScreenState();
}

class _TableDetailScreenState extends State<TableDetailScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';

  // Owner-managed category list (Menu Management → category icon), kept
  // live here so a category added/removed/renamed there shows up
  // immediately instead of this screen showing a stale, hardcoded list.
  List<String> get _categories =>
      ['All', ...CategoryService.instance.categories.value];

  List<MenuItem> get _filteredItems => SampleData.menuItems.where((item) {
        final catStillExists = CategoryService.instance.categories.value
            .contains(_selectedCategory);
        final matchCat = _selectedCategory == 'All' ||
            !catStillExists ||
            item.category == _selectedCategory;
        final matchSearch =
            item.name.toLowerCase().contains(_searchQuery.toLowerCase());
        return matchCat && matchSearch && item.isAvailable;
      }).toList();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RestaurantTable>>(
      valueListenable: TableService.instance.tables,
      builder: (context, tables, _) {
        final table = tables.firstWhere((t) => t.id == widget.tableId);
        final color = _statusColor(table.status);

        return Scaffold(
          appBar: AppBar(
            title: Text(table.name),
            actions: [
              IconButton(
                icon: const Icon(Icons.front_hand_outlined),
                tooltip: 'Call Waiter',
                onPressed: () => _callWaiter(context, table),
              ),
              IconButton(
                icon: const Icon(Icons.qr_code_2_outlined),
                tooltip: 'QR Menu',
                onPressed: () => showTableQrDialog(context, table),
              ),
              if (!table.isEmpty)
                IconButton(
                  icon: const Icon(Icons.compare_arrows),
                  tooltip: 'Transfer / Merge',
                  onPressed: () => _showTransferMergeSheet(context, table),
                ),
            ],
          ),
          body: Column(
            children: [
              _TableStatusBar(table: table, color: color),
              Expanded(
                child: DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      const TabBar(
                        labelColor: AppColors.primaryOrange,
                        tabs: [
                          Tab(text: 'Order'),
                          Tab(text: 'Add Items'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _OrderTab(table: table),
                            _MenuTab(
                              items: _filteredItems,
                              categories: _categories,
                              selectedCategory: _selectedCategory,
                              onCategory: (c) =>
                                  setState(() => _selectedCategory = c),
                              onSearch: (q) => setState(() => _searchQuery = q),
                              onAdd: (item) {
                                SoundService.playBeep();
                                TableService.instance.addItem(table.id, item);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: _ActionBar(table: table),
        );
      },
    );
  }

  void _callWaiter(BuildContext context, RestaurantTable table) {
    TableService.instance.callWaiter(table.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Waiter called for ${table.name}.'),
        backgroundColor: AppColors.primaryBlue,
      ),
    );
  }

  void _showTransferMergeSheet(BuildContext context, RestaurantTable table) {
    final others = TableService.instance.tables.value
        .where((t) => t.id != table.id)
        .toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: TabBar(
                  labelColor: AppColors.primaryOrange,
                  tabs: [Tab(text: 'Transfer'), Tab(text: 'Merge')],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    ListView(
                      children: others
                          .where((t) => t.status == TableStatus.empty)
                          .map((t) => ListTile(
                                leading: const Icon(Icons.table_restaurant,
                                    color: AppColors.accentGreen),
                                title: Text(t.name),
                                subtitle: const Text('Empty · available'),
                                onTap: () {
                                  TableService.instance
                                      .transferTable(table.id, t.id);
                                  Navigator.pop(ctx);
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content:
                                            Text('Transferred to ${t.name}')),
                                  );
                                },
                              ))
                          .toList(),
                    ),
                    ListView(
                      children: others
                          .where((t) => t.status != TableStatus.empty)
                          .map((t) => ListTile(
                                leading: Icon(Icons.merge,
                                    color: _statusColor(t.status)),
                                title: Text(t.name),
                                subtitle: Text(
                                    '${t.itemCount} item(s) · ₹${t.grandTotal.toStringAsFixed(0)}'),
                                onTap: () {
                                  TableService.instance
                                      .mergeTables(table.id, t.id);
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text('Merged with ${t.name}')),
                                  );
                                },
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TableStatusBar extends StatelessWidget {
  final RestaurantTable table;
  final Color color;
  const _TableStatusBar({required this.table, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(radius: 6, backgroundColor: color),
          const SizedBox(width: 8),
          Text(
            _statusLabel(table.status),
            style: TextStyle(
                color: _statusTextColor(color), fontWeight: FontWeight.bold),
          ),
          const Spacer(),
          if (table.mergedWithLabel != null)
            Text('Merged: ${table.mergedWithLabel}',
                style: const TextStyle(fontSize: 12)),
          if (table.itemCount > 0) ...[
            const SizedBox(width: 8),
            Text('₹${table.grandTotal.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ],
      ),
    );
  }
}

class _OrderTab extends StatelessWidget {
  final RestaurantTable table;
  const _OrderTab({required this.table});

  @override
  Widget build(BuildContext context) {
    final hasServed = table.servedItems.isNotEmpty;
    final hasPending = table.cart.isNotEmpty;
    final hasActive = table.activeRounds.isNotEmpty;

    if (!hasServed && !hasPending && !hasActive) {
      return Center(
        child: Text('No items yet — add from the "Add Items" tab',
            style: TextStyle(color: AppDynamic.textSecondary(context))),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── Already-served items — editable so staff can correct what
        // was actually delivered (wrong item served, forgot to ring one
        // in, etc). Changes save straight to the table record, which is
        // what the customer's live order tracker reads from.
        if (hasServed) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: _SectionHeader(
                  label: 'Served',
                  icon: Icons.check_circle_outline,
                  color: AppColors.accentGreen,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline,
                    color: AppColors.accentGreen, size: 20),
                tooltip: 'Add a served item',
                onPressed: () => _showItemPicker(
                  context,
                  onSelect: (item) =>
                      TableService.instance.addServedItem(table.id, item),
                ),
              ),
            ],
          ),
          ...List.generate(table.servedItems.length, (i) {
            final c = table.servedItems[i];
            return Card(
              color: AppDynamic.card(context),
              child: ListTile(
                leading: MenuItemAvatar(
                  imageBase64: c.item.imageBase64,
                  emoji: c.item.emoji,
                  size: 40,
                  emojiFontSize: 22,
                ),
                title: Text(c.item.name),
                subtitle: c.notes.isEmpty
                    ? Text('₹${c.item.price.toStringAsFixed(2)} each')
                    : Text(
                        '₹${c.item.price.toStringAsFixed(2)} each · ${c.notes}',
                        style: const TextStyle(
                            color: AppColors.primaryOrange,
                            fontStyle: FontStyle.italic)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                      onPressed: () => TableService.instance
                          .updateServedItemQty(table.id, i, -1),
                    ),
                    Text('${c.quantity}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                      onPressed: () => TableService.instance
                          .updateServedItemQty(table.id, i, 1),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.errorRed, size: 20),
                      onPressed: () => _confirmRemove(
                        context,
                        itemName: c.item.name,
                        onConfirm: () =>
                            TableService.instance.removeServedItem(table.id, i),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 4),
        ],

        // ── Pending/new-round items (editable, not yet sent or in kitchen) ─
        if (hasPending) ...[
          _SectionHeader(
            label: hasServed ? 'New Round (unsent)' : 'Order',
            icon: hasServed
                ? Icons.add_shopping_cart_outlined
                : Icons.receipt_long_outlined,
            color: hasServed ? AppColors.amber : AppColors.primaryOrange,
          ),
          ...List.generate(table.cart.length, (i) {
            final c = table.cart[i];
            return Card(
              child: ListTile(
                leading: MenuItemAvatar(
                  imageBase64: c.item.imageBase64,
                  emoji: c.item.emoji,
                  size: 40,
                  emojiFontSize: 22,
                ),
                title: Text(c.item.name),
                subtitle: c.notes.isEmpty
                    ? Text('₹${c.item.price.toStringAsFixed(2)} each')
                    : Text(
                        '₹${c.item.price.toStringAsFixed(2)} each · ${c.notes}',
                        style: const TextStyle(
                            color: AppColors.primaryOrange,
                            fontStyle: FontStyle.italic)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.note_add_outlined, size: 20),
                      tooltip: 'Special instructions',
                      onPressed: () => _editNotes(context, table, i, c),
                    ),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () =>
                          TableService.instance.updateQty(table.id, i, -1),
                    ),
                    Text('${c.quantity}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () =>
                          TableService.instance.updateQty(table.id, i, 1),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.errorRed),
                      onPressed: () =>
                          TableService.instance.removeItem(table.id, i),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],

        // ── Rounds still in the kitchen — editable, and every change is
        // mirrored onto that round's order document so the Kitchen
        // Display System (and the guest's tracker) shows the same list.
        if (hasActive) ...[
          for (var r = 0; r < table.activeRounds.length; r++) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.soup_kitchen_outlined,
                          size: 15,
                          color: _kitchenStatusColor(
                              table.activeRounds[r].status)),
                      const SizedBox(width: 6),
                      Text(
                        table.activeRounds.length > 1
                            ? 'IN KITCHEN — ROUND ${r + 1}'
                            : 'IN KITCHEN',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                            color: _kitchenStatusColor(
                                table.activeRounds[r].status)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              _kitchenStatusColor(table.activeRounds[r].status)
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _kitchenStatusLabel(table.activeRounds[r].status),
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _kitchenStatusColor(
                                  table.activeRounds[r].status)),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.add_circle_outline,
                      color: _kitchenStatusColor(table.activeRounds[r].status),
                      size: 20),
                  tooltip: 'Add item to this round',
                  onPressed: () => _showItemPicker(
                    context,
                    onSelect: (item) => TableService.instance
                        .addActiveRoundItem(
                            table.id, table.activeRounds[r].billId, item),
                  ),
                ),
              ],
            ),
            ...List.generate(table.activeRounds[r].items.length, (i) {
              final c = table.activeRounds[r].items[i];
              final billId = table.activeRounds[r].billId;
              return Card(
                color: _kitchenStatusColor(table.activeRounds[r].status)
                    .withValues(alpha: 0.06),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                      color: _kitchenStatusColor(table.activeRounds[r].status)
                          .withValues(alpha: 0.3)),
                ),
                child: ListTile(
                  leading: MenuItemAvatar(
                    imageBase64: c.item.imageBase64,
                    emoji: c.item.emoji,
                    size: 40,
                    emojiFontSize: 22,
                  ),
                  title: Text(c.item.name),
                  subtitle: c.notes.isEmpty
                      ? Text('₹${c.item.price.toStringAsFixed(2)} each')
                      : Text(
                          '₹${c.item.price.toStringAsFixed(2)} each · ${c.notes}',
                          style: const TextStyle(
                              color: AppColors.primaryOrange,
                              fontStyle: FontStyle.italic)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        onPressed: () => TableService.instance
                            .updateActiveRoundItemQty(table.id, billId, i, -1),
                      ),
                      Text('${c.quantity}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, size: 20),
                        onPressed: () => TableService.instance
                            .updateActiveRoundItemQty(table.id, billId, i, 1),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: AppColors.errorRed, size: 20),
                        onPressed: () => _confirmRemove(
                          context,
                          itemName: c.item.name,
                          onConfirm: () => TableService.instance
                              .removeActiveRoundItem(table.id, billId, i),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
        ],

        // ── Grand-total footer ────────────────────────────────────────────
        if (hasServed || hasPending || hasActive) ...[
          const Divider(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Grand Total',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              Text(
                '₹${table.grandTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.primaryOrange),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _confirmRemove(BuildContext context,
      {required String itemName, required VoidCallback onConfirm}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove item?'),
        content:
            Text('Remove $itemName from this order? This updates the kitchen '
                "display and the customer's order screen immediately."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
            onPressed: () {
              onConfirm();
              Navigator.pop(ctx);
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showItemPicker(BuildContext context,
      {required ValueChanged<MenuItem> onSelect}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        expand: false,
        builder: (_, scrollController) => _ItemPickerSheet(
          scrollController: scrollController,
          onSelect: (item) {
            Navigator.pop(ctx);
            onSelect(item);
          },
        ),
      ),
    );
  }

  void _editNotes(
      BuildContext context, RestaurantTable table, int i, CartItem c) {
    final controller = TextEditingController(text: c.notes);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Special Instructions'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final preset in [
                  'Extra Gravy',
                  'Less Spice',
                  'No Onion',
                  'Extra Spicy'
                ])
                  ActionChip(
                    label: Text(preset),
                    onPressed: () => controller.text = preset,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                  labelText: 'Note', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              table.cart[i] = c.copyWith(notes: controller.text.trim());
              TableService.instance.updateQty(table.id, i, 0);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ─── Simple menu-item picker used to add a single item straight onto a
// served list or an in-kitchen round (as opposed to the main "Add Items"
// tab, which always adds to the pending, not-yet-sent cart). ────────────
class _ItemPickerSheet extends StatefulWidget {
  final ScrollController scrollController;
  final ValueChanged<MenuItem> onSelect;
  const _ItemPickerSheet(
      {required this.scrollController, required this.onSelect});

  @override
  State<_ItemPickerSheet> createState() => _ItemPickerSheetState();
}

class _ItemPickerSheetState extends State<_ItemPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final items = SampleData.menuItems
        .where((m) =>
            m.isAvailable &&
            m.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: AppDynamic.divider(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              autofocus: false,
              onChanged: (q) => setState(() => _query = q),
              decoration: InputDecoration(
                hintText: 'Search food...',
                prefixIcon: const Icon(Icons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              controller: widget.scrollController,
              itemCount: items.length,
              itemBuilder: (_, i) {
                final item = items[i];
                return ListTile(
                  leading: MenuItemAvatar(
                    imageBase64: item.imageBase64,
                    emoji: item.emoji,
                    size: 36,
                    emojiFontSize: 20,
                  ),
                  title: Text(item.name),
                  subtitle: Text('₹${item.price.toStringAsFixed(2)}'),
                  onTap: () => widget.onSelect(item),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const _SectionHeader(
      {required this.label, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(label.toUpperCase(),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                  color: color)),
        ],
      ),
    );
  }
}

class _MenuTab extends StatelessWidget {
  final List<MenuItem> items;
  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String> onCategory;
  final ValueChanged<String> onSearch;
  final ValueChanged<MenuItem> onAdd;

  const _MenuTab({
    required this.items,
    required this.categories,
    required this.selectedCategory,
    required this.onCategory,
    required this.onSearch,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            onChanged: onSearch,
            decoration: InputDecoration(
              hintText: 'Search food...',
              prefixIcon: const Icon(Icons.search),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final c in categories)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(c),
                    selected: selectedCategory == c,
                    onSelected: (_) => onCategory(c),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.5,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onAdd(item),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppDynamic.card(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppDynamic.divider(context)),
                  ),
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MenuItemAvatar(
                        imageBase64: item.imageBase64,
                        emoji: item.emoji,
                        size: 34,
                        emojiFontSize: 22,
                      ),
                      const Spacer(),
                      Text(item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('₹${item.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                              color: AppColors.primaryOrange,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  final RestaurantTable table;
  const _ActionBar({required this.table});

  @override
  Widget build(BuildContext context) {
    if (table.isEmpty) return const SizedBox.shrink();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // "Send to Kitchen" shows any time there are unsent pending
            // items — regardless of whether another round is already
            // cooking (table.status == preparing) for this same table.
            if (table.cart.isNotEmpty)
              Expanded(
                child: FilledButton.icon(
                  onPressed: () =>
                      TableService.instance.sendToKitchen(table.id),
                  icon: const Icon(Icons.soup_kitchen_outlined),
                  label: Text(
                      table.servedItems.isEmpty && table.activeRounds.isEmpty
                          ? 'Send to Kitchen'
                          : 'Send Add-on to Kitchen'),
                ),
              ),
            // "Mark Served" targets whichever active round has been
            // marked Ready first — a table can have several rounds in
            // flight at once, so this always advances the oldest one
            // that's actually ready to go out, leaving any round still
            // New/Preparing untouched.
            if (table.activeRounds
                .any((r) => r.status == KitchenStatus.ready)) ...[
              if (table.cart.isNotEmpty) const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    final ready = table.activeRounds
                        .firstWhere((r) => r.status == KitchenStatus.ready);
                    TableService.instance.markServed(ready.billId);
                  },
                  icon: const Icon(Icons.room_service_outlined),
                  label: const Text('Mark Served'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryOrange),
                ),
              ),
            ],
            if (table.status == TableStatus.occupied &&
                table.cart.isEmpty &&
                table.activeRounds.isEmpty)
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => TableService.instance.requestBill(table.id),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Request Bill'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue),
                ),
              ),
            if (table.status == TableStatus.billRequested) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => TableService.instance.backToDining(table.id),
                  icon: const Icon(Icons.undo),
                  label: const Text('Back to Dining'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _splitBill(context),
                  icon: const Icon(Icons.call_split),
                  label: const Text('Split Bill'),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryOrange),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _generateBill(context),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Generate Bill'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accentGreen),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _splitBill(BuildContext context) {
    showSplitBillDialog(
      context: context,
      billLabel: table.mergedWithLabel == null
          ? table.name
          : '${table.name} (${table.mergedWithLabel})',
      // Use allItems so the split covers every served round + pending items.
      items: List.from(table.allItems),
      grandTotal: table.grandTotal,
      customerType: table.customerType,
      onOrderCreated: (_) {},
      onAllSettled: () => TableService.instance.closeTableAfterSplit(table.id),
    );
  }

  void _showUpiDialog(
    BuildContext context,
    String upiId, {
    required VoidCallback onPaymentConfirmed,
  }) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Text('🟢', style: TextStyle(fontSize: 22)),
            SizedBox(width: 8),
            Text('Pay via UPI'),
          ],
        ),
        content: upiId.isEmpty
            ? const Text(
                'No UPI ID configured.\nPlease ask the owner/admin to set a UPI ID in Settings.',
                style: TextStyle(color: AppColors.mediumGray),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: AppColors.primaryOrange.withOpacity(0.4)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: SizedBox(
                      width: 180,
                      height: 180,
                      child: QrImageView(
                        data: 'upi://pay?pa=$upiId&pn=Restaurant'
                            '&am=${table.grandTotal.toStringAsFixed(2)}',
                        version: QrVersions.auto,
                        size: 180,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Scan QR or pay to',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.mediumGray)),
                  const SizedBox(height: 4),
                  SelectableText(
                    upiId,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.primaryOrange,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Once the guest has paid, confirm below to generate\n'
                    'and print the bill.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.mediumGray),
                  ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Not Yet'),
          ),
          if (upiId.isNotEmpty)
            FilledButton.icon(
              onPressed: () {
                // Close the QR dialog first, then run the same
                // settle-and-print flow the manual "Settle Bill" button
                // uses — so confirming a UPI payment here goes straight
                // to generating/printing the bill instead of dropping
                // the staff back on the payment-method screen.
                Navigator.pop(dialogCtx);
                onPaymentConfirmed();
              },
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Payment Received'),
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentGreen),
            ),
        ],
      ),
    );
  }

  void _settleAndDispatch(
    BuildContext pageContext,
    BuildContext dialogCtx,
    String paymentMethod,
  ) {
    final order = TableService.instance
        .generateBill(table.id, paymentMethod: paymentMethod);
    Navigator.pop(dialogCtx); // close "Confirm Payment"
    Navigator.pop(pageContext); // close Table Detail, back to table grid
    ScaffoldMessenger.of(pageContext).showSnackBar(
      SnackBar(
        content: Text('${table.name} bill settled · $paymentMethod'),
        backgroundColor: AppColors.accentGreen,
      ),
    );
    _showDispatchSheet(pageContext, order);
  }

  void _generateBill(BuildContext context) {
    final allItems = table.allItems;
    final roundsInfo = table.servedItems.isNotEmpty
        ? '${table.servedItems.fold<int>(0, (s, c) => s + c.quantity)} served'
            ' + ${table.cart.fold<int>(0, (s, c) => s + c.quantity)} pending'
        : null;
    String selectedMethod = table.paymentMethod;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.accentGreen),
              SizedBox(width: 8),
              Text('Confirm Payment'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${table.name} · '
                  '${allItems.fold<int>(0, (s, c) => s + c.quantity)} item(s)'),
              if (roundsInfo != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(roundsInfo,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.primaryOrange)),
                ),
              const Divider(),
              Text('Total: ₹${table.grandTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: AppColors.primaryOrange)),
              const SizedBox(height: 12),
              const Text('Payment Method',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.mediumGray)),
              const SizedBox(height: 6),
              Row(
                children: ['Cash', 'UPI'].map((pm) {
                  final selected = pm == selectedMethod;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        setDialogState(() => selectedMethod = pm);
                        if (pm == 'UPI') {
                          await SettingsService.instance.ready;
                          final upiId =
                              SettingsService.instance.getString('upi_id');
                          if (!ctx.mounted) return;
                          _showUpiDialog(
                            ctx,
                            upiId,
                            onPaymentConfirmed: () =>
                                _settleAndDispatch(context, ctx, 'UPI'),
                          );
                        }
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primaryOrange
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected
                                ? AppColors.primaryOrange
                                : AppColors.mediumGray.withOpacity(0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              pm == 'Cash'
                                  ? Icons.payments_outlined
                                  : Icons.qr_code_scanner,
                              size: 16,
                              color: selected ? Colors.white : null,
                            ),
                            const SizedBox(width: 6),
                            Text(pm,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: selected ? Colors.white : null,
                                )),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton.icon(
              onPressed: () => _settleAndDispatch(context, ctx, selectedMethod),
              icon: const Icon(Icons.print),
              label: const Text('Settle Bill'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDispatchSheet(BuildContext context, Order order) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                  '${order.tableNo} · ₹${order.amount.toStringAsFixed(2)} settled',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined,
                  color: AppColors.primaryOrange),
              title: const Text('Print Bill'),
              subtitle: const Text('Opens the system print dialog'),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.printReceipt(order);
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat, color: AppColors.accentGreen),
              title: const Text('Send on WhatsApp'),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.sendWhatsApp(order);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share PDF'),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.sharePdf(order);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
