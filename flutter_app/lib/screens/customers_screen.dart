import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

class CustomersScreen extends StatefulWidget {
  final void Function(String route) onNavigate;

  const CustomersScreen({super.key, required this.onNavigate});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;

    final q = _search.trim().toLowerCase();
    final visible = prov.customers.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q) ||
          c.email.toLowerCase().contains(q) ||
          c.vatNumber.toLowerCase().contains(q);
    }).toList();

    final withDebtCount = visible.where((c) => c.debt > 0).length;
    final totalDebt = visible.fold(0.0, (s, c) => s + c.debt);

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('customers', ar), '${visible.length}', AppTheme.primaryEmerald),
                const SizedBox(width: 8),
                _kpi(context, AppStrings.t('customer_debt', ar), '${totalDebt.toStringAsFixed(0)} $cur', AppTheme.dangerRed),
                const SizedBox(width: 8),
                _kpi(context, ar ? 'عملاء بذمم' : 'With Balance', '$withDebtCount', AppTheme.warningAmber),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      hintText: AppStrings.t('search', ar),
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    final buffer = StringBuffer('ID,Name,Phone,Email,VATNumber,Address,Debt\n');
                    for (final c in visible) {
                      buffer.writeln('${c.id},"${c.name}",${c.phone},${c.email},"${c.vatNumber}","${c.address}",${c.debt}');
                    }
                    WhatsAppService.exportCsvAndShare(
                      fileName: 'ostora_customers.csv',
                      csvContent: buffer.toString(),
                    );
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(AppStrings.t('export_csv', ar)),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    itemBuilder: (_, idx) {
                      final c = visible[idx];
                      final custInvoices = prov.invoices.where((i) => i.customerId == c.id || i.customerName == c.name).length;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: AppTheme.primaryEmerald,
                                      foregroundColor: Colors.white,
                                      child: Text(c.name.trim().isNotEmpty ? String.fromCharCode(c.name.trim().runes.first) : '?'),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                          Text(
                                            '${c.phone}${c.vatNumber.isNotEmpty ? ' · VAT: ${c.vatNumber}' : ''}',
                                            style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                                          ),
                                          if (c.address.isNotEmpty)
                                            Text(c.address, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (c.debt > 0 ? AppTheme.dangerRed : AppTheme.successGreen).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${c.debt.toStringAsFixed(0)} $cur',
                                        style: TextStyle(
                                          color: c.debt > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    TextButton.icon(
                                      onPressed: () => _showStatement(context, prov, ar, cur, c),
                                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                                      label: Text('${AppStrings.t('statement', ar)} ($custInvoices)'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () {
                                        final msg = ar
                                            ? 'السلام عليكم ${c.name}، تذكير ودي بخصوص الرصيد المستحق وقدره ${c.debt.toStringAsFixed(2)} $cur لدى ${prov.settings.companyName}. شاكرين تعاونكم.'
                                            : 'Dear ${c.name}, friendly reminder regarding outstanding balance of ${c.debt.toStringAsFixed(2)} $cur with ${prov.settings.companyName}.';
                                        WhatsAppService.sendWhatsApp(phone: c.phone, message: msg);
                                      },
                                      icon: const Icon(Icons.chat_rounded, color: Colors.green, size: 17),
                                      label: Text(AppStrings.t('whatsapp_reminder', ar)),
                                    ),
                                    TextButton.icon(
                                      onPressed: () async {
                                        if (c.debt <= 0) {
                                          widget.onNavigate('vouchers');
                                          return;
                                        }
                                        await prov.saveVoucher(Voucher(
                                          id: 'VCH-${DateTime.now().millisecondsSinceEpoch % 10000}',
                                          type: VoucherType.receipt,
                                          partyName: c.name,
                                          partyPhone: c.phone,
                                          amount: c.debt,
                                          reason: ar ? 'سداد رصيد عميل' : 'Customer balance receipt',
                                          paymentMethod: 'Cash',
                                          date: DateTime.now(),
                                        ));
                                        widget.onNavigate('vouchers');
                                      },
                                      icon: const Icon(Icons.payments_rounded, size: 17),
                                      label: Text(AppStrings.t('create_receipt', ar)),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 20),
                                      onPressed: () => _openForm(context, prov, ar, existing: c),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed, size: 20),
                                      onPressed: () => prov.deleteCustomer(c.id),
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
        icon: const Icon(Icons.person_add_rounded),
        label: Text(AppStrings.t('add_customer', ar)),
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

  void _showStatement(BuildContext context, AppProvider prov, bool ar, String cur, Customer c) {
    final dayFmt = DateFormat('yyyy-MM-dd');
    final invs = prov.invoices.where((i) => i.customerId == c.id || i.customerName == c.name).toList();
    final vchs = prov.vouchers.where((v) => v.partyName == c.name).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${AppStrings.t('statement', ar)}: ${c.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              '${c.phone}${c.vatNumber.isNotEmpty ? ' · VAT: ${c.vatNumber}' : ''} · ${AppStrings.t('debt', ar)}: ${c.debt.toStringAsFixed(2)} $cur',
              style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
            ),
            const Divider(height: 20),
            if (invs.isEmpty && vchs.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text(AppStrings.t('no_data', ar))),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ...invs.map((inv) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.receipt_long_rounded, color: AppTheme.primaryEmerald, size: 18),
                          title: Text('${inv.id} (${dayFmt.format(inv.date)})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text('${AppStrings.t('paid_amount', ar)}: ${inv.paid.toStringAsFixed(2)} | ${AppStrings.t('remaining_amount', ar)}: ${inv.remaining.toStringAsFixed(2)}'),
                          trailing: Text('${inv.total.toStringAsFixed(2)} $cur', style: const TextStyle(fontWeight: FontWeight.w800)),
                        )),
                    ...vchs.map((v) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.payments_rounded, color: AppTheme.successGreen, size: 18),
                          title: Text('${v.id} (${dayFmt.format(v.date)})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text(v.reason),
                          trailing: Text('-${v.amount.toStringAsFixed(2)} $cur', style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.successGreen)),
                        )),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ar ? 'إغلاق' : 'Close')),
          ],
        ),
      ),
    );
  }

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Customer? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final vatCtrl = TextEditingController(text: existing?.vatNumber ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final debtCtrl = TextEditingController(text: existing != null ? existing.debt.toString() : '0');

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
              Text(
                existing == null ? AppStrings.t('add_customer', ar) : AppStrings.t('edit', ar),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: AppStrings.t('full_name', ar))),
              const SizedBox(height: 10),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: AppStrings.t('phone', ar))),
              const SizedBox(height: 10),
              TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: AppStrings.t('email', ar))),
              const SizedBox(height: 10),
              TextField(controller: vatCtrl, decoration: InputDecoration(labelText: AppStrings.t('vat_number', ar))),
              const SizedBox(height: 10),
              TextField(controller: addrCtrl, decoration: InputDecoration(labelText: AppStrings.t('address', ar))),
              const SizedBox(height: 10),
              TextField(controller: debtCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('debt', ar))),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  prov.saveCustomer(
                    Customer(
                      id: existing?.id ?? 'C-${100 + prov.customers.length + 1}',
                      name: nameCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      email: emailCtrl.text.trim(),
                      vatNumber: vatCtrl.text.trim(),
                      address: addrCtrl.text.trim(),
                      debt: double.tryParse(debtCtrl.text) ?? 0.0,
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
      emailCtrl.dispose();
      vatCtrl.dispose();
      addrCtrl.dispose();
      debtCtrl.dispose();
    });
  }
}
