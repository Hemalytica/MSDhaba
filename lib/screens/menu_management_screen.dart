import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/menu_service.dart';
import '../services/category_service.dart';

class _VegToggleOption extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _VegToggleOption({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : Colors.transparent,
          border: Border.all(color: selected ? color : AppColors.mediumGray),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            VegDot(isVeg: label == 'Veg', size: 14),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? color : AppColors.darkGray,
                )),
          ],
        ),
      ),
    );
  }
}

class MenuManagementScreen extends StatefulWidget {
  const MenuManagementScreen({super.key});

  @override
  State<MenuManagementScreen> createState() => _MenuManagementScreenState();
}

class _MenuManagementScreenState extends State<MenuManagementScreen> {
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String _filterCat = 'All';
  // 'All' | 'Veg' | 'Non-Veg'
  String _filterVeg = 'All';
  bool _isGridView = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<MenuItem> _filtered(List<MenuItem> items) => items.where((item) {
        final matchSearch =
            item.name.toLowerCase().contains(_search.toLowerCase());
        // If the category currently selected in the filter chip row was
        // renamed or deleted elsewhere (e.g. via Manage Categories), fall
        // back to 'All' instead of silently showing an empty list.
        final catStillExists =
            CategoryService.instance.categories.value.contains(_filterCat);
        final matchCat = _filterCat == 'All' ||
            !catStillExists ||
            item.category == _filterCat;
        final matchVeg = _filterVeg == 'All' ||
            (_filterVeg == 'Veg' ? item.isVeg : !item.isVeg);
        return matchSearch && matchCat && matchVeg;
      }).toList();

  void _showAddEditDialog({MenuItem? item}) {
    final nameCtrl = TextEditingController(text: item?.name ?? '');
    final priceCtrl = TextEditingController(text: item?.price.toString() ?? '');
    final availableCats = CategoryService.instance.categories.value;
    if (availableCats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Add a category first (tap the category icon above).'),
      ));
      return;
    }
    String selectedCat = (item != null && availableCats.contains(item.category))
        ? item.category
        // New item: default to whatever category the list is currently
        // filtered to (so the item you just added doesn't silently vanish
        // under a different, unrelated filter) — falling back to the
        // first category only when the filter is 'All'.
        : (availableCats.contains(_filterCat) ? _filterCat : availableCats.first);
    String selectedEmoji = item?.emoji ?? '🍽️';
    bool selectedIsVeg = item?.isVeg ?? true;
    String? selectedImageBase64 = item?.imageBase64;

    Future<void> pickPhoto(StateSetter setDialogState) async {
      try {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          // Downscale + compress on the way in so the resulting base64
          // string stays well under Firestore's 1MB-per-document limit —
          // there's no separate image storage/CDN wired up, the photo is
          // just stored inline on the item like its other fields.
          maxWidth: 800,
          imageQuality: 70,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        setDialogState(() => selectedImageBase64 = base64Encode(bytes));
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not load that photo. Try another one.'),
          ));
        }
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(item == null ? 'Add Menu Item' : 'Edit Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: () => pickPhoto(setDialogState),
                      child: MenuItemAvatar(
                        imageBase64: selectedImageBase64,
                        emoji: selectedEmoji,
                        size: 84,
                        borderRadius: 14,
                        emojiFontSize: 36,
                      ),
                    ),
                    Positioned(
                      bottom: -4,
                      right: -4,
                      child: Material(
                        color: AppColors.primaryOrange,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => pickPhoto(setDialogState),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(Icons.camera_alt,
                                size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    if (selectedImageBase64 != null)
                      Positioned(
                        top: -4,
                        left: -4,
                        child: Material(
                          color: AppColors.errorRed,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () =>
                                setDialogState(() => selectedImageBase64 = null),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child:
                                  Icon(Icons.close, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    selectedImageBase64 != null
                        ? 'Tap to change photo'
                        : 'Tap to add a photo (optional)',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.mediumGray),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Item Name', prefixIcon: Icon(Icons.fastfood)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Price (₹)',
                    prefixIcon: Icon(Icons.currency_rupee)),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedCat,
                decoration: const InputDecoration(
                    labelText: 'Category',
                    prefixIcon: Icon(Icons.category_outlined)),
                items: availableCats
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setDialogState(() => selectedCat = v!),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _VegToggleOption(
                      label: 'Veg',
                      color: AppColors.accentGreen,
                      selected: selectedIsVeg,
                      onTap: () =>
                          setDialogState(() => selectedIsVeg = true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _VegToggleOption(
                      label: 'Non-Veg',
                      color: AppColors.errorRed,
                      selected: !selectedIsVeg,
                      onTap: () =>
                          setDialogState(() => selectedIsVeg = false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                    content: Text('Enter an item name.'),
                  ));
                  return;
                }
                Navigator.pop(ctx);
                if (item == null) {
                  MenuService.instance.addItem(MenuItem(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    name: name,
                    price: double.tryParse(priceCtrl.text) ?? 0,
                    category: selectedCat,
                    emoji: selectedEmoji,
                    isVeg: selectedIsVeg,
                    imageBase64: selectedImageBase64,
                  ));
                  // Clear search text and the diet filter (but keep the
                  // category filter, which the dialog already matched
                  // above) so the item just added is actually visible
                  // instead of silently sitting behind a stale filter.
                  setState(() {
                    _search = '';
                    _searchCtrl.clear();
                    _filterVeg = 'All';
                  });
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('"$name" added to $selectedCat.'),
                    backgroundColor: AppColors.accentGreen,
                  ));
                } else {
                  MenuService.instance.updateItem(MenuItem(
                    id: item.id,
                    name: name,
                    price: double.tryParse(priceCtrl.text) ?? item.price,
                    category: selectedCat,
                    emoji: item.emoji,
                    description: item.description,
                    rating: item.rating,
                    isAvailable: item.isAvailable,
                    isVeg: selectedIsVeg,
                    imageBase64: selectedImageBase64,
                  ));
                }
              },
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryOrange),
              child: Text(item == null ? 'Add' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showManageCategoriesDialog() {
    final addCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Manage Categories'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: addCtrl,
                        decoration: const InputDecoration(
                          labelText: 'New category (e.g. Starters)',
                          isDense: true,
                        ),
                        onSubmitted: (_) async {
                          final ok = await CategoryService.instance
                              .addCategory(addCtrl.text);
                          if (!ok && addCtrl.text.trim().isNotEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('That category already exists.')),
                            );
                          }
                          addCtrl.clear();
                          setDialogState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.add_circle,
                          color: AppColors.primaryOrange),
                      onPressed: () async {
                        final ok = await CategoryService.instance
                            .addCategory(addCtrl.text);
                        if (!ok && addCtrl.text.trim().isNotEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('That category already exists.')),
                          );
                        }
                        addCtrl.clear();
                        setDialogState(() {});
                      },
                    ),
                  ],
                ),
                const Divider(height: 20),
                ValueListenableBuilder<List<String>>(
                  valueListenable: CategoryService.instance.categories,
                  builder: (context, cats, _) {
                    if (cats.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('No categories yet. Add one above.',
                            style: TextStyle(color: AppColors.mediumGray)),
                      );
                    }
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: cats.length,
                        itemBuilder: (_, i) {
                          final cat = cats[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.category_outlined,
                                color: AppColors.primaryOrange),
                            title: Text(cat),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined,
                                      color: AppColors.mediumGray),
                                  tooltip: 'Rename',
                                  onPressed: () =>
                                      _showRenameCategoryDialog(cat),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: AppColors.errorRed),
                                  tooltip: 'Delete',
                                  onPressed: () => _confirmDeleteCategory(cat),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameCategoryDialog(String category) {
    final renameCtrl = TextEditingController(text: category);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Rename Category'),
        content: TextField(
          controller: renameCtrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final newName = renameCtrl.text.trim();
              Navigator.pop(ctx);
              if (newName.isEmpty || newName == category) return;
              final ok = await CategoryService.instance
                  .renameCategory(category, newName);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(ok
                    ? 'Renamed "$category" to "$newName" — menu items updated.'
                    : 'A category named "$newName" already exists.'),
                backgroundColor:
                    ok ? AppColors.accentGreen : AppColors.errorRed,
              ));
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.primaryOrange),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteCategory(String category) {
    final itemsInCategory = MenuService.instance.items.value
        .where((m) => m.category == category)
        .length;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category?'),
        content: Text(itemsInCategory > 0
            ? 'Remove "$category"? $itemsInCategory menu item(s) still use it '
                'and will need a new category — reassign or delete them first '
                'from Menu Management.'
            : 'Remove "$category" from your categories?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: itemsInCategory > 0
                ? null
                : () {
                    Navigator.pop(ctx);
                    CategoryService.instance.deleteCategory(category);
                  },
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _deleteItem(MenuItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text('Remove "${item.name}" from the menu?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              MenuService.instance.deleteItem(item.id);
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<MenuItem>>(
      valueListenable: MenuService.instance.items,
      builder: (context, allItems, _) {
        final items = _filtered(allItems);
        return Scaffold(
          appBar: AppBar(
            title: Text('Menu Management',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppDynamic.textPrimary(context))),
            backgroundColor: AppDynamic.card(context),
            elevation: 1,
            actions: [
              IconButton(
                icon: const Icon(Icons.category_outlined),
                tooltip: 'Manage Categories',
                onPressed: _showManageCategoriesDialog,
                color: AppDynamic.textPrimary(context),
              ),
              IconButton(
                icon: Icon(_isGridView
                    ? Icons.view_list_outlined
                    : Icons.grid_view_outlined),
                onPressed: () => setState(() => _isGridView = !_isGridView),
                color: AppDynamic.textPrimary(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAddEditDialog(),
            backgroundColor: AppColors.primaryOrange,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Add Item',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          body: Column(
            children: [
              // Search & Filter
              Container(
                color: AppDynamic.card(context),
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: 'Search menu items...',
                        prefixIcon: const Icon(Icons.search),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 0),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        fillColor: AppDynamic.inputFill(context),
                        filled: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<List<String>>(
                      valueListenable: CategoryService.instance.categories,
                      builder: (context, dynamicCats, _) {
                        final cats = ['All', ...dynamicCats];
                        return SizedBox(
                          height: 36,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: cats.length,
                            itemBuilder: (_, i) {
                              final cat = cats[i];
                              final sel = cat == _filterCat;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(cat),
                                  selected: sel,
                                  selectedColor: AppColors.primaryOrange,
                                  labelStyle: TextStyle(
                                    color: sel
                                        ? Colors.white
                                        : AppColors.darkGray,
                                    fontSize: 12,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _filterCat = cat),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text('Diet:',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.mediumGray)),
                        const SizedBox(width: 8),
                        ...['All', 'Veg', 'Non-Veg'].map((v) {
                          final sel = v == _filterVeg;
                          final color = v == 'Veg'
                              ? AppColors.accentGreen
                              : v == 'Non-Veg'
                                  ? AppColors.errorRed
                                  : AppColors.primaryOrange;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(v),
                              selected: sel,
                              selectedColor: color,
                              labelStyle: TextStyle(
                                color: sel ? Colors.white : AppColors.darkGray,
                                fontSize: 12,
                              ),
                              onSelected: (_) =>
                                  setState(() => _filterVeg = v),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),

              // Stats bar
              Container(
                color: AppDynamic.tint(context),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.restaurant_menu,
                        size: 16, color: AppColors.primaryOrange),
                    const SizedBox(width: 6),
                    Text('${items.length} items',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryOrange,
                            fontSize: 13)),
                    const Spacer(),
                    Text(
                        '${items.where((i) => i.isAvailable).length} available',
                        style: const TextStyle(
                            color: AppColors.accentGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),

              // List / Grid
              Expanded(
                child: _isGridView
                    ? _buildGrid(items)
                    : _buildList(items),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildList(List<MenuItem> items) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final item = items[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: MenuItemAvatar(
              imageBase64: item.imageBase64,
              emoji: item.emoji,
              size: 48,
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                VegDot(isVeg: item.isVeg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(item.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            subtitle: Text(
                '${item.category} · ₹${item.price.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 12)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: item.isAvailable,
                  activeColor: AppColors.accentGreen,
                  onChanged: (v) =>
                      MenuService.instance.toggleAvailability(item.id, v),
                ),
                PopupMenuButton<String>(
                  icon:
                      const Icon(Icons.more_vert, color: AppColors.mediumGray),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'edit',
                        child: Row(children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Edit')
                        ])),
                    const PopupMenuItem(
                        value: 'delete',
                        child: Row(children: [
                          Icon(Icons.delete_outline,
                              size: 18, color: AppColors.errorRed),
                          SizedBox(width: 8),
                          Text('Delete',
                              style: TextStyle(color: AppColors.errorRed))
                        ])),
                  ],
                  onSelected: (v) {
                    if (v == 'edit') _showAddEditDialog(item: item);
                    if (v == 'delete') _deleteItem(item);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGrid(List<MenuItem> items) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1.1,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final item = items[i];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Expanded(
                child: Container(
                  color: AppDynamic.tint(context),
                  width: double.infinity,
                  child: (item.imageBase64 != null &&
                          item.imageBase64!.isNotEmpty)
                      ? Image.memory(
                          base64Decode(item.imageBase64!),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          errorBuilder: (_, __, ___) => Center(
                              child: Text(item.emoji,
                                  style: const TextStyle(fontSize: 40))),
                        )
                      : Center(
                          child: Text(item.emoji,
                              style: const TextStyle(fontSize: 40))),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VegDot(isVeg: item.isVeg),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(item.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('₹${item.price.toStringAsFixed(2)}',
                            style: const TextStyle(
                                color: AppColors.primaryOrange,
                                fontWeight: FontWeight.bold)),
                        Switch(
                          value: item.isAvailable,
                          activeColor: AppColors.accentGreen,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (v) =>
                              MenuService.instance.toggleAvailability(item.id, v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
