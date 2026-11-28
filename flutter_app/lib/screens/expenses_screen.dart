import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../theme/app_theme.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String _search = '';
  String _catFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;

    final categories = prov.expenses.map((e) => e.category).where((c) => c.isNotEmpty).toSet().toList();
    final q = _search.trim().toLowerCase();
    final visible = prov.expenses.where((e) {
      if (_catFilter != 'all' && e.category != _catFilter) return false;
      if (q.isEmpty) return true;
      return e.title.toLowerCase().contains(q) || e.category.toLowerCase().contains(q);
    }).toList();

    final visibleTotal = visible.fold(0.0, (s, e) => s + e.amount);

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('expenses', ar), '${visibleTotal.toStringAsFixed(0)} $cur', AppTheme.dangerRed),
                const SizedBox(width: 8),
                _kpi(context, ar ? 'العمليات' : 'Entries', '${visible.length}', AppTheme.primaryEmerald),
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
          if (categories.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: ['all', ...categories].map((c) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      selected: _catFilter == c,
                      label: Text(c == 'all' ? AppStrings.t('all', ar) : c),
                      onSelected: (_) => setState(() => _catFilter = c),
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: visible.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    itemBuilder: (_, idx) {
                      final e = visible[idx];
                      final bankIdx = prov.banks.indexWhere((b) => b.id == e.paidFromBankId);
                      final bankLabel = bankIdx != -1 ? (ar ? prov.banks[bankIdx].nameAr : prov.banks[bankIdx].nameEn) : e.paidFromBankId;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${e.category} · $bankLabel · ${DateFormat('yyyy-MM-dd').format(e.date)}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${e.amount.toStringAsFixed(0)} $cur',
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.dangerRed),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => _openForm(context, prov, ar, existing: e),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed, size: 20),
                                  onPressed: () => prov.deleteExpense(e.id),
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
        icon: const Icon(Icons.add_rounded),
        label: Text(AppStrings.t('add_expense', ar)),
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

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Expense? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? (ar ? 'تشغيل' : 'Operations'));
    final amtCtrl = TextEditingController(text: existing != null ? existing.amount.toString() : '');
    var selectedBankId = existing?.paidFromBankId ?? (prov.banks.isNotEmpty ? prov.banks.first.id : 'cash');
    if (prov.banks.isNotEmpty && !prov.banks.any((b) => b.id == selectedBankId)) {
      selectedBankId = prov.banks.first.id;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? AppStrings.t('add_expense', ar) : AppStrings.t('edit', ar),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: InputDecoration(labelText: AppStrings.t('reason', ar))),
                const SizedBox(height: 10),
                TextField(controller: catCtrl, decoration: InputDecoration(labelText: AppStrings.t('category', ar))),
                const SizedBox(height: 10),
                TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('amount', ar))),
                if (prov.banks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: selectedBankId,
                    decoration: InputDecoration(labelText: AppStrings.t('pay_account', ar)),
                    items: prov.banks.map((b) => DropdownMenuItem(value: b.id, child: Text(ar ? b.nameAr : b.nameEn))).toList(),
                    onChanged: (v) => setModalState(() => selectedBankId = v ?? selectedBankId),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                  onPressed: () {
                    final amt = double.tryParse(amtCtrl.text) ?? 0.0;
                    if (titleCtrl.text.trim().isEmpty || amt <= 0) return;
                    prov.saveExpense(
                      Expense(
                        id: existing?.id ?? 'EXP-${900 + prov.expenses.length + 1}',
                        title: titleCtrl.text.trim(),
                        category: catCtrl.text.trim(),
                        amount: amt,
                        paidFromBankId: selectedBankId,
                        date: existing?.date ?? DateTime.now(),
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
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      catCtrl.dispose();
      amtCtrl.dispose();
    });
  }
}
