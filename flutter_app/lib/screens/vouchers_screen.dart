import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../services/pdf_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

class VouchersScreen extends StatefulWidget {
  const VouchersScreen({super.key});

  @override
  State<VouchersScreen> createState() => _VouchersScreenState();
}

class _VouchersScreenState extends State<VouchersScreen> {
  VoucherType _tab = VoucherType.receipt;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;
    final dayFmt = DateFormat('yyyy-MM-dd');

    final totalReceipts = prov.vouchers.where((v) => v.type == VoucherType.receipt).fold(0.0, (s, v) => s + v.amount);
    final totalPayments = prov.vouchers.where((v) => v.type == VoucherType.payment).fold(0.0, (s, v) => s + v.amount);
    final netCash = totalReceipts - totalPayments;

    final q = _search.trim().toLowerCase();
    final items = prov.vouchers.where((v) {
      if (v.type != _tab) return false;
      if (q.isEmpty) return true;
      return v.partyName.toLowerCase().contains(q) || v.id.toLowerCase().contains(q) || v.reason.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('receipt_voucher', ar), '${totalReceipts.toStringAsFixed(0)} $cur', AppTheme.successGreen),
                const SizedBox(width: 8),
                _kpi(context, AppStrings.t('payment_voucher', ar), '${totalPayments.toStringAsFixed(0)} $cur', AppTheme.dangerRed),
                const SizedBox(width: 8),
                _kpi(context, ar ? 'صافي التدفق' : 'Net Flow', '${netCash.toStringAsFixed(0)} $cur', netCash >= 0 ? AppTheme.primaryEmerald : AppTheme.dangerRed),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: SegmentedButton<VoucherType>(
              segments: [
                ButtonSegment(value: VoucherType.receipt, label: Text(AppStrings.t('receipt_voucher', ar))),
                ButtonSegment(value: VoucherType.payment, label: Text(AppStrings.t('payment_voucher', ar))),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final v = items[idx];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('${v.id} · ${dayFmt.format(v.date)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                                    Text(
                                      '${v.amount.toStringAsFixed(2)} $cur',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: _tab == VoucherType.receipt ? AppTheme.successGreen : AppTheme.dangerRed,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(v.partyName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                Text('${v.reason} · ${v.paymentMethod}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.print_rounded, color: AppTheme.primaryEmerald),
                                      onPressed: () => PdfService.printVoucher(voucher: v, company: prov.settings),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.chat_rounded, color: Colors.green),
                                      onPressed: () {
                                        final label = _tab == VoucherType.receipt ? 'سند قبض' : 'سند صرف';
                                        WhatsAppService.sendWhatsApp(
                                          phone: v.partyPhone,
                                          message: '$label رقم ${v.id} بمبلغ ${v.amount.toStringAsFixed(2)} $cur - ${v.partyName}. البيان: ${v.reason}',
                                        );
                                      },
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _openForm(context, prov, ar, existing: v),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed),
                                      onPressed: () => prov.deleteVoucher(v.id),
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
        icon: const Icon(Icons.add_rounded),
        label: Text(AppStrings.t('add_voucher', ar)),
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

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Voucher? existing}) {
    final partyCtrl = TextEditingController(text: existing?.partyName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.partyPhone ?? '');
    final amtCtrl = TextEditingController(text: existing != null ? existing.amount.toString() : '');
    final reasonCtrl = TextEditingController(text: existing?.reason ?? '');
    var type = existing?.type ?? _tab;
    const methods = ['Cash', 'AlRajhi Bank', 'Bank Transfer', 'POS Card'];
    var payMethod = existing != null && methods.contains(existing.paymentMethod) ? existing.paymentMethod : 'Cash';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final partyList = type == VoucherType.receipt
              ? prov.customers.map((c) => (c.id, c.name, c.phone, c.debt)).toList()
              : prov.suppliers.map((s) => (s.id, s.name, s.phone, s.payable)).toList();

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<VoucherType>(
                    segments: [
                      ButtonSegment(value: VoucherType.receipt, label: Text(AppStrings.t('receipt_voucher', ar))),
                      ButtonSegment(value: VoucherType.payment, label: Text(AppStrings.t('payment_voucher', ar))),
                    ],
                    selected: {type},
                    onSelectionChanged: (s) => setModalState(() => type = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (partyList.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      value: null,
                      decoration: InputDecoration(
                        labelText: type == VoucherType.receipt ? AppStrings.t('customers', ar) : AppStrings.t('suppliers', ar),
                      ),
                      items: partyList
                          .map((p) => DropdownMenuItem(value: p.$1, child: Text('${p.$2} (${p.$4.toStringAsFixed(0)})')))
                          .toList(),
                      onChanged: (pid) {
                        if (pid == null) return;
                        final found = partyList.firstWhere((p) => p.$1 == pid);
                        setModalState(() {
                          partyCtrl.text = found.$2;
                          phoneCtrl.text = found.$3;
                          if (amtCtrl.text.isEmpty && found.$4 > 0) amtCtrl.text = found.$4.toStringAsFixed(2);
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: partyCtrl, decoration: InputDecoration(labelText: AppStrings.t('client', ar))),
                  const SizedBox(height: 10),
                  TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: AppStrings.t('phone', ar))),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('amount', ar)))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: payMethod,
                          decoration: InputDecoration(labelText: AppStrings.t('payment_method', ar)),
                          items: methods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                          onChanged: (v) => setModalState(() => payMethod = v ?? 'Cash'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: reasonCtrl, decoration: InputDecoration(labelText: AppStrings.t('reason', ar))),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                    onPressed: () {
                      final amt = double.tryParse(amtCtrl.text) ?? 0.0;
                      if (partyCtrl.text.trim().isEmpty || amt <= 0) return;
                      prov.saveVoucher(
                        Voucher(
                          id: existing?.id ?? 'VCH-${500 + prov.vouchers.length + 1}',
                          type: type,
                          partyName: partyCtrl.text.trim(),
                          partyPhone: phoneCtrl.text.trim(),
                          amount: amt,
                          reason: reasonCtrl.text.trim(),
                          paymentMethod: payMethod,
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
          );
        },
      ),
    ).whenComplete(() {
      partyCtrl.dispose();
      phoneCtrl.dispose();
      amtCtrl.dispose();
      reasonCtrl.dispose();
    });
  }
}
