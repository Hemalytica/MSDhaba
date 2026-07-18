import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/inventory_service.dart';

bool _isCurrentUserAdmin() => FirebaseAuth.instance.currentUser != null;

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late bool _isAdmin;

  @override
  void initState() {
    super.initState();
    _isAdmin = _isCurrentUserAdmin();
  }

  List<InventoryItem> _lowStock(List<InventoryItem> items) =>
      items.where((i) => i.isLowStock).toList();

  // ── Add / Edit dialog ─────────────────────────────────────────────────
  void _showItemDialog({InventoryItem? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final availCtrl =
        TextEditingController(text: existing?.available.toString() ?? '');
    final minCtrl =
        TextEditingController(text: existing?.minimum.toString() ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? '');
    final formKey = GlobalKey<FormState>();
    final isEdit = existing != null;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? 'Edit Item' : 'Add Inventory Item',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Item Name',
                    prefixIcon: Icon(Icons.label_outline),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: availCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Available Quantity',
                    prefixIcon: Icon(Icons.inventory_outlined),
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (double.tryParse(v.trim()) == null) {
                      return 'Enter a valid number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: minCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Minimum (reorder point)',
                    prefixIcon: Icon(Icons.low_priority),
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (double.tryParse(v.trim()) == null) {
                      return 'Enter a valid number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: unitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Unit  (kg / pcs / L …)',
                    prefixIcon: Icon(Icons.straighten),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryOrange),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final name = nameCtrl.text.trim();
              final available = double.parse(availCtrl.text.trim());
              final minimum = double.parse(minCtrl.text.trim());
              final unit = unitCtrl.text.trim();
              if (isEdit) {
                await InventoryService.instance.updateItem(existing.copyWith(
                  name: name,
                  available: available,
                  minimum: minimum,
                  unit: unit,
                ));
              } else {
                await InventoryService.instance.addItem(InventoryItem(
                  name: name,
                  available: available,
                  minimum: minimum,
                  unit: unit,
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(isEdit ? '$name updated' : '$name added'),
                    backgroundColor: AppColors.accentGreen,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(isEdit ? 'Save Changes' : 'Add Item'),
          ),
        ],
      ),
    );
  }

  // ── Delete confirm ────────────────────────────────────────────────────
  void _confirmDelete(InventoryItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Item'),
        content: Text('Remove "${item.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.errorRed),
            onPressed: () async {
              await InventoryService.instance.deleteItem(item.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${item.name} removed'),
                    backgroundColor: AppColors.errorRed,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<InventoryItem>>(
      valueListenable: InventoryService.instance.items,
      builder: (context, _items, __) {
        final _lowStock = this._lowStock(_items);
        return Scaffold(
          appBar: AppBar(
            title: Text('Inventory',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppDynamic.textPrimary(context))),
            backgroundColor: AppDynamic.card(context),
            elevation: 1,
            actions: [
              if (_isAdmin)
                IconButton(
                  icon: const Icon(Icons.add, color: AppColors.primaryOrange),
                  tooltip: 'Add Item',
                  onPressed: () => _showItemDialog(),
                ),
            ],
          ),
          body: Column(
            children: [
              // ── Low-stock alert ──────────────────────────────────────────
              if (_lowStock.isNotEmpty)
                Container(
                  width: double.infinity,
                  color: AppDynamic.isDark(context)
                      ? const Color(0xFF2C1F00)
                      : const Color(0xFFFFF3CD),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: AppDynamic.isDark(context)
                              ? const Color(0xFFFFB300)
                              : const Color(0xFFFF8F00),
                          size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '⚠️ ${_lowStock.length} item(s) running low: '
                          '${_lowStock.map((i) => i.name).join(', ')}',
                          style: TextStyle(
                              fontSize: 13,
                              color: AppDynamic.isDark(context)
                                  ? const Color(0xFFFFCC80)
                                  : const Color(0xFF5D4037),
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Stats ────────────────────────────────────────────────────
              Container(
                color: AppDynamic.card(context),
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _InventoryStat('Total Items', '${_items.length}',
                        AppDynamic.textPrimary(context)),
                    Container(
                        height: 30,
                        width: 1,
                        color: AppDynamic.divider(context)),
                    _InventoryStat(
                        'Low Stock', '${_lowStock.length}', AppColors.errorRed),
                    Container(
                        height: 30,
                        width: 1,
                        color: AppDynamic.divider(context)),
                    _InventoryStat('OK', '${_items.length - _lowStock.length}',
                        AppColors.accentGreen),
                  ],
                ),
              ),

              // ── List ─────────────────────────────────────────────────────
              Expanded(
                child: _items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 64,
                                color: AppDynamic.textSecondary(context)
                                    .withOpacity(0.4)),
                            const SizedBox(height: 12),
                            Text('No inventory items yet',
                                style: TextStyle(
                                    color: AppDynamic.textSecondary(context),
                                    fontSize: 15)),
                            if (_isAdmin) ...[
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: () => _showItemDialog(),
                                icon: const Icon(Icons.add),
                                label: const Text('Add first item'),
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final item = _items[i];
                          final isLow = item.isLowStock;
                          final progress = (item.available / (item.minimum * 3))
                              .clamp(0.0, 1.0);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: isLow
                                  ? BorderSide(
                                      color:
                                          AppColors.errorRed.withOpacity(0.3))
                                  : BorderSide.none,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: isLow
                                                  ? AppColors.errorRed
                                                      .withOpacity(0.1)
                                                  : AppColors.accentGreen
                                                      .withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Icon(
                                              isLow
                                                  ? Icons.warning_outlined
                                                  : Icons.check_circle_outline,
                                              color: isLow
                                                  ? AppColors.errorRed
                                                  : AppColors.accentGreen,
                                              size: 18,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(item.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14)),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: isLow
                                                  ? AppColors.errorRed
                                                      .withOpacity(0.1)
                                                  : AppColors.accentGreen
                                                      .withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              isLow ? 'Low Stock' : 'Adequate',
                                              style: TextStyle(
                                                  color: isLow
                                                      ? AppColors.errorRed
                                                      : AppColors.accentGreen,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                          if (_isAdmin) ...[
                                            const SizedBox(width: 4),
                                            SizedBox(
                                              width: 32,
                                              height: 32,
                                              child: IconButton(
                                                padding: EdgeInsets.zero,
                                                iconSize: 18,
                                                icon: const Icon(
                                                    Icons.edit_outlined),
                                                color: AppColors.primaryOrange,
                                                tooltip: 'Edit',
                                                onPressed: () =>
                                                    _showItemDialog(
                                                        existing: item),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 32,
                                              height: 32,
                                              child: IconButton(
                                                padding: EdgeInsets.zero,
                                                iconSize: 18,
                                                icon: const Icon(
                                                    Icons.delete_outline),
                                                color: AppColors.errorRed,
                                                tooltip: 'Delete',
                                                onPressed: () =>
                                                    _confirmDelete(item),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Text(
                                        '${item.available} ${item.unit}',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: isLow
                                              ? AppColors.errorRed
                                              : AppDynamic.textPrimary(context),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '(min: ${item.minimum} ${item.unit})',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.mediumGray),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: progress,
                                      backgroundColor:
                                          AppDynamic.divider(context),
                                      valueColor: AlwaysStoppedAnimation(
                                        isLow
                                            ? AppColors.errorRed
                                            : AppColors.accentGreen,
                                      ),
                                      minHeight: 6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InventoryStat extends StatelessWidget {
  final String label, value;
  final Color color;

  const _InventoryStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: color)),
        Text(label,
            style: const TextStyle(fontSize: 11, color: AppColors.mediumGray)),
      ],
    );
  }
}
