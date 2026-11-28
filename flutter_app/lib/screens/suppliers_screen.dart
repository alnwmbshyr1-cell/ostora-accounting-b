import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

class SuppliersScreen extends StatefulWidget {
  final void Function(String route) onNavigate;

  const SuppliersScreen({super.key, required this.onNavigate});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;

    final q = _search.trim().toLowerCase();
    final visible = prov.suppliers.where((s) {
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) || s.phone.toLowerCase().contains(q) || s.category.toLowerCase().contains(q);
    }).toList();

    final totalPayable = visible.fold(0.0, (s, x) => s + x.payable);

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('suppliers', ar), '${visible.length}', AppTheme.primaryEmerald),
                const SizedBox(width: 8),
                _kpi(context, AppStrings.t('supplier_debt', ar), '${totalPayable.toStringAsFixed(0)} $cur', AppTheme.dangerRed),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: AppStrings.t('search', ar),
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    itemBuilder: (_, idx) {
                      final s = visible[idx];
                      final supPos = prov.purchaseOrders.where((po) => po.supplierId == s.id || po.supplierName == s.name).length;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                          Text('${s.category} · ${s.phone}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${s.payable.toStringAsFixed(0)} $cur',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: s.payable > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    TextButton.icon(
                                      onPressed: () => _showStatement(context, prov, ar, cur, s),
                                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                                      label: Text('${AppStrings.t('statement', ar)} ($supPos)'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => widget.onNavigate('purchase_orders'),
                                      icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                                      label: Text(AppStrings.t('create_po', ar)),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.chat_rounded, color: Colors.green, size: 20),
                                      onPressed: () {
                                        final msg = ar
                                            ? 'السلام عليكم ${s.name}، رسالة من ${prov.settings.companyName} بخصوص طلبات التوريد.'
                                            : 'Hello ${s.name}, message from ${prov.settings.companyName} regarding supply orders.';
                                        WhatsAppService.sendWhatsApp(phone: s.phone, message: msg);
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 20),
                                      onPressed: () => _openForm(context, prov, ar, existing: s),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed, size: 20),
                                      onPressed: () => prov.deleteSupplier(s.id),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, prov, ar),
        icon: const Icon(Icons.add_business_rounded),
        label: Text(AppStrings.t('add_supplier', ar)),
      ),
    );
  }

  Widget _kpi(BuildContext context, String label, String val, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accent)),
        ],
      ),
    );
  }

  void _showStatement(BuildContext context, AppProvider prov, bool ar, String cur, Supplier s) {
    final dayFmt = DateFormat('yyyy-MM-dd');
    final pos = prov.purchaseOrders.where((po) => po.supplierId == s.id || po.supplierName == s.name).toList();

    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${AppStrings.t('statement', ar)}: ${s.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${s.phone} · ${AppStrings.t('supplier_debt', ar)}: ${s.payable.toStringAsFixed(2)} $cur', style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
            const Divider(height: 20),
            if (pos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text(AppStrings.t('no_data', ar))),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView(
                  shrinkWrap: true,
                  children: pos
                      .map((po) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${po.id} · ${po.productName} × ${po.quantity}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            subtitle: Text(dayFmt.format(po.date)),
                            trailing: Text('${po.total.toStringAsFixed(2)} $cur', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ))
                      .toList(),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ar ? 'إغلاق' : 'Close')),
          ],
        ),
      ),
    );
  }

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Supplier? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? '');
    final payCtrl = TextEditingController(text: existing != null ? existing.payable.toString() : '0');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(existing == null ? AppStrings.t('add_supplier', ar) : AppStrings.t('edit', ar), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: AppStrings.t('full_name', ar))),
              const SizedBox(height: 10),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: AppStrings.t('phone', ar))),
              const SizedBox(height: 10),
              TextField(controller: catCtrl, decoration: InputDecoration(labelText: AppStrings.t('category', ar))),
              const SizedBox(height: 10),
              TextField(controller: payCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('supplier_debt', ar))),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  prov.saveSupplier(
                    Supplier(
                      id: existing?.id ?? 'S-${200 + prov.suppliers.length + 1}',
                      name: nameCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      category: catCtrl.text.trim(),
                      payable: double.tryParse(payCtrl.text) ?? 0.0,
                    ),
                    isEdit: existing != null,
                  );
                  Navigator.pop(ctx);
                },
                child: Text(AppStrings.t('save', ar)),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      catCtrl.dispose();
      payCtrl.dispose();
    });
  }
}
