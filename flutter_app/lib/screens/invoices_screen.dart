import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../services/pdf_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

class _DraftInvoiceItem {
  final TextEditingController skuCtrl;
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController discCtrl;
  final TextEditingController vatCtrl;
  String unit;

  _DraftInvoiceItem({
    String sku = '',
    String name = '',
    this.unit = 'حبة',
    double qty = 1.0,
    double price = 0.0,
    double disc = 0.0,
    double vat = 15.0,
  })  : skuCtrl = TextEditingController(text: sku),
        nameCtrl = TextEditingController(text: name),
        qtyCtrl = TextEditingController(text: qty % 1 == 0 ? qty.toInt().toString() : qty.toString()),
        priceCtrl = TextEditingController(text: price.toString()),
        discCtrl = TextEditingController(text: disc % 1 == 0 ? disc.toInt().toString() : disc.toString()),
        vatCtrl = TextEditingController(text: vat % 1 == 0 ? vat.toInt().toString() : vat.toString());

  double get qty => double.tryParse(qtyCtrl.text) ?? 0.0;
  double get price => double.tryParse(priceCtrl.text) ?? 0.0;
  double get disc => (double.tryParse(discCtrl.text) ?? 0.0).clamp(0.0, 100.0);
  double get vat => (double.tryParse(vatCtrl.text) ?? 15.0).clamp(0.0, 100.0);

  double get lineTotal => qty * price * (1 - disc / 100);
  double get lineVat => lineTotal * vat / 100;

  InvoiceItem toModel() => InvoiceItem(
        sku: skuCtrl.text.trim(),
        name: nameCtrl.text.trim(),
        unit: unit,
        qty: qty,
        price: price,
        disc: disc,
        vat: vat,
      );

  void dispose() {
    skuCtrl.dispose();
    nameCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
    discCtrl.dispose();
    vatCtrl.dispose();
  }
}

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  String _search = '';
  String _filter = 'all';

  static const List<String> _unitKeys = ['حبة', 'كرتون', 'كيلو', 'خدمة', 'سنة'];
  static const List<String> _payMethodKeys = ['تحويل بنكي', 'نقدي', 'شبكة', 'آجل', 'فيزا'];

  String _unitLabel(String key, bool ar) {
    if (ar) return key;
    switch (key) {
      case 'حبة':
        return 'Pcs';
      case 'كرتون':
        return 'Carton';
      case 'كيلو':
        return 'Kg';
      case 'خدمة':
        return 'Service';
      case 'سنة':
        return 'Year';
      default:
        return key;
    }
  }

  String _normalizeUnit(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'pcs':
      case 'حبة':
        return 'حبة';
      case 'carton':
      case 'كرتون':
        return 'كرتون';
      case 'kg':
      case 'كيلو':
        return 'كيلو';
      case 'service':
      case 'خدمة':
        return 'خدمة';
      case 'year':
      case 'سنة':
        return 'سنة';
      default:
        return _unitKeys.contains(raw) ? raw : 'حبة';
    }
  }

  String _payMethodLabel(String key, bool ar) {
    if (ar) return key;
    switch (key) {
      case 'تحويل بنكي':
        return 'Bank Transfer';
      case 'نقدي':
        return 'Cash';
      case 'شبكة':
        return 'POS / Card';
      case 'آجل':
        return 'Credit';
      case 'فيزا':
        return 'Visa';
      default:
        return key;
    }
  }

  String _normalizePayMethod(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'bank transfer':
      case 'تحويل بنكي':
        return 'تحويل بنكي';
      case 'cash':
      case 'نقدي':
        return 'نقدي';
      case 'card':
      case 'pos / card':
      case 'شبكة':
        return 'شبكة';
      case 'credit':
      case 'آجل':
        return 'آجل';
      case 'visa':
      case 'فيزا':
        return 'فيزا';
      default:
        return _payMethodKeys.contains(raw) ? raw : 'تحويل بنكي';
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final baseCur = prov.settings.currency;
    final dayFmt = DateFormat('yyyy-MM-dd');

    final filtered = prov.invoices.where((inv) {
      final matchesFilter = _filter == 'all' || inv.status.name == _filter;
      final q = _search.toLowerCase();
      final matchesSearch = q.isEmpty ||
          inv.customerName.toLowerCase().contains(q) ||
          inv.id.toLowerCase().contains(q) ||
          inv.orderNo.toLowerCase().contains(q);
      return matchesFilter && matchesSearch;
    }).toList();

    final countMap = <String, int>{
      'all': prov.invoices.length,
      'paid': prov.invoices.where((i) => i.status == InvoiceStatus.paid).length,
      'pending': prov.invoices.where((i) => i.status == InvoiceStatus.pending).length,
      'overdue': prov.invoices.where((i) => i.status == InvoiceStatus.overdue).length,
    };

    return Scaffold(
      body: Column(
        children: [
          // Executive Invoices KPI Strip
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _miniKpi(
                  context,
                  AppStrings.t('total_sales', ar),
                  '${prov.totalSales.toStringAsFixed(0)} $baseCur',
                  AppTheme.primaryEmerald,
                ),
                const SizedBox(width: 8),
                _miniKpi(
                  context,
                  AppStrings.t('collected', ar),
                  '${prov.totalCollectedInvoices.toStringAsFixed(0)} $baseCur',
                  AppTheme.successGreen,
                ),
                const SizedBox(width: 8),
                _miniKpi(
                  context,
                  AppStrings.t('remaining_amount', ar),
                  '${prov.totalRemainingReceivables.toStringAsFixed(0)} $baseCur',
                  AppTheme.dangerRed,
                ),
                const SizedBox(width: 8),
                _miniKpi(
                  context,
                  AppStrings.t('collection_rate', ar),
                  '${prov.collectionRatePct.toStringAsFixed(0)}%',
                  AppTheme.accentGold,
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
                if (prov.invoices.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: AppStrings.t('delete_all', ar),
                    onPressed: () => _confirmDeleteAll(context, prov, ar),
                    icon: const Icon(Icons.delete_sweep_rounded, color: AppTheme.dangerRed),
                  ),
                ],
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: ['all', 'paid', 'pending', 'overdue'].map((st) {
                final active = _filter == st;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    selected: active,
                    label: Text('${AppStrings.t(st, ar)} (${countMap[st] ?? 0})'),
                    onSelected: (_) => setState(() => _filter = st),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final inv = filtered[idx];
                      final invCur = inv.currency.isNotEmpty ? inv.currency : baseCur;
                      final stColor = inv.status == InvoiceStatus.paid
                          ? AppTheme.successGreen
                          : inv.status == InvoiceStatus.overdue
                              ? AppTheme.dangerRed
                              : AppTheme.warningAmber;
                      final paidAmt = inv.status == InvoiceStatus.paid ? inv.total : inv.paid;
                      final remainAmt = inv.status == InvoiceStatus.paid ? 0.0 : inv.remaining;
                      final overdueDate = inv.isOverdue;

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
                                    Expanded(
                                      child: Wrap(
                                        spacing: 8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(inv.id, style: const TextStyle(fontWeight: FontWeight.w800)),
                                          if (inv.orderNo.isNotEmpty)
                                            Text(
                                              '#${inv.orderNo}',
                                              style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                                            ),
                                          if (inv.items.isNotEmpty)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.primaryEmerald.withValues(alpha: 0.1),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '${inv.items.length} ${ar ? 'صنف' : 'items'}',
                                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.primaryEmerald),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: stColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        AppStrings.t(inv.status.name, ar),
                                        style: TextStyle(color: stColor, fontWeight: FontWeight.w700, fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(inv.customerName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                if (inv.description.isNotEmpty)
                                  Text(inv.description, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                                const SizedBox(height: 4),
                                Text(
                                  '${dayFmt.format(inv.date)}  ·  ${AppStrings.t('due_date', ar)}: ${dayFmt.format(inv.dueDate)}  ·  ${_payMethodLabel(inv.paymentMethod, ar)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: overdueDate ? AppTheme.dangerRed : Theme.of(context).hintColor,
                                    fontWeight: overdueDate ? FontWeight.w700 : FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${AppStrings.t('subtotal', ar)}: ${inv.subtotal.toStringAsFixed(2)} | ${AppStrings.t('vat_15', ar)}: ${inv.vat.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    Text(
                                      '${inv.total.toStringAsFixed(2)} $invCur',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${AppStrings.t('paid_amount', ar)}: ${paidAmt.toStringAsFixed(2)} $invCur',
                                      style: const TextStyle(fontSize: 12, color: AppTheme.successGreen, fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      '${AppStrings.t('remaining_amount', ar)}: ${remainAmt.toStringAsFixed(2)} $invCur',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: remainAmt > 0.01 ? AppTheme.dangerRed : AppTheme.successGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (inv.status != InvoiceStatus.paid) ...[
                                      ActionChip(
                                        backgroundColor: AppTheme.accentGold,
                                        side: BorderSide.none,
                                        avatar: const Icon(Icons.check_circle_outline_rounded, size: 16, color: Colors.black87),
                                        label: Text(
                                          AppStrings.t('mark_paid', ar),
                                          style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w800, fontSize: 12),
                                        ),
                                        onPressed: () => prov.markInvoicePaid(inv.id),
                                      ),
                                      if (remainAmt > 0.01)
                                        ActionChip(
                                          backgroundColor: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                                          side: BorderSide.none,
                                          avatar: const Icon(Icons.payments_outlined, size: 15, color: AppTheme.primaryEmerald),
                                          label: Text(
                                            AppStrings.t('partial_pay', ar),
                                            style: const TextStyle(color: AppTheme.primaryEmerald, fontWeight: FontWeight.w700, fontSize: 12),
                                          ),
                                          onPressed: () => _openPartialPayDialog(context, prov, ar, inv, invCur),
                                        ),
                                    ],
                                    IconButton(
                                      tooltip: AppStrings.t('print_pdf', ar),
                                      icon: const Icon(Icons.print_rounded, color: AppTheme.primaryEmerald),
                                      onPressed: () => PdfService.printTaxInvoice(invoice: inv, company: prov.settings),
                                    ),
                                    IconButton(
                                      tooltip: 'QR ZATCA',
                                      icon: const Icon(Icons.qr_code_2_rounded, color: AppTheme.accentGold),
                                      onPressed: () => _showQrDialog(context, inv, prov.settings),
                                    ),
                                    IconButton(
                                      tooltip: AppStrings.t('whatsapp', ar),
                                      icon: const Icon(Icons.chat_rounded, color: Colors.green),
                                      onPressed: () {
                                        final msg = ar
                                            ? 'السلام عليكم ${inv.customerName}، مرفق تفاصيل الفاتورة الضريبية رقم ${inv.id} بمبلغ إجمالي ${inv.total.toStringAsFixed(2)} $invCur (شامل الضريبة). المدفوع: ${paidAmt.toStringAsFixed(2)} $invCur، المتبقي: ${remainAmt.toStringAsFixed(2)} $invCur. شكراً لتعاملكم مع ${prov.settings.companyName}.'
                                            : 'Hello ${inv.customerName}, Tax Invoice ${inv.id} total ${inv.total.toStringAsFixed(2)} $invCur. Paid: ${paidAmt.toStringAsFixed(2)} $invCur, Remaining: ${remainAmt.toStringAsFixed(2)} $invCur from ${prov.settings.companyName}.';
                                        WhatsAppService.sendWhatsApp(phone: inv.customerPhone, message: msg);
                                      },
                                    ),
                                    IconButton(
                                      tooltip: AppStrings.t('share_email', ar),
                                      icon: const Icon(Icons.email_outlined),
                                      onPressed: () => WhatsAppService.sendEmail(
                                        to: inv.customerEmail,
                                        subject: 'Tax Invoice ${inv.id} - ${prov.settings.companyName}',
                                        body: 'Customer: ${inv.customerName}\nTotal: ${inv.total.toStringAsFixed(2)} $invCur\nRemaining: ${remainAmt.toStringAsFixed(2)} $invCur',
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: AppStrings.t('edit', ar),
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _openForm(context, prov, ar, existing: inv),
                                    ),
                                    IconButton(
                                      tooltip: AppStrings.t('delete', ar),
                                      icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed),
                                      onPressed: () => _confirmDelete(context, prov, ar, inv.id),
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
        label: Text(AppStrings.t('add_invoice', ar)),
      ),
    );
  }

  Widget _miniKpi(BuildContext context, String label, String value, Color accent) {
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
          Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accent)),
        ],
      ),
    );
  }

  void _openPartialPayDialog(BuildContext context, AppProvider prov, bool ar, Invoice inv, String cur) {
    final amtCtrl = TextEditingController(text: inv.remaining.toStringAsFixed(2));
    String selectedBankId = prov.banks.isNotEmpty ? prov.banks.first.id : '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('${AppStrings.t('partial_pay', ar)} · ${inv.id}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${AppStrings.t('remaining_amount', ar)}: ${inv.remaining.toStringAsFixed(2)} $cur',
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.dangerRed),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${AppStrings.t('amount', ar)} ($cur)'),
              ),
              if (prov.banks.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: prov.banks.any((b) => b.id == selectedBankId) ? selectedBankId : prov.banks.first.id,
                  decoration: InputDecoration(labelText: AppStrings.t('pay_account', ar)),
                  items: prov.banks
                      .map((b) => DropdownMenuItem(value: b.id, child: Text(ar ? b.nameAr : b.nameEn)))
                      .toList(),
                  onChanged: (v) => setDlgState(() => selectedBankId = v ?? selectedBankId),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
              onPressed: () async {
                final val = double.tryParse(amtCtrl.text) ?? 0.0;
                if (val <= 0) return;
                await prov.recordInvoicePayment(inv.id, val, bankId: selectedBankId);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(AppStrings.t('save', ar)),
            ),
          ],
        ),
      ),
    ).whenComplete(amtCtrl.dispose);
  }

  void _showQrDialog(BuildContext context, Invoice inv, CompanySettings company) {
    final qrData = PdfService.buildZatcaQrPayload(
      sellerName: company.companyName,
      vatNumber: company.taxNumber,
      timestampIso: inv.date.toIso8601String(),
      totalWithVat: inv.total.toStringAsFixed(2),
      vatAmount: inv.vat.toStringAsFixed(2),
    );
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('ZATCA QR · ${inv.id}'),
        content: SizedBox(width: 220, height: 220, child: Center(child: QrImageView(data: qrData, size: 200))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Invoice? existing}) {
    final firstCust = prov.customers.isNotEmpty ? prov.customers.first : null;
    String selectedCustomerId = existing?.customerId ?? firstCust?.id ?? '';

    final clientCtrl = TextEditingController(text: existing?.customerName ?? firstCust?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.customerPhone ?? firstCust?.phone ?? '');
    final vatCtrl = TextEditingController(text: existing?.customerVat ?? firstCust?.vatNumber ?? '');
    final addressCtrl = TextEditingController(text: existing?.customerAddress ?? firstCust?.address ?? '');
    final emailCtrl = TextEditingController(text: existing?.customerEmail ?? firstCust?.email ?? '');
    final orderCtrl = TextEditingController(
      text: (existing != null && existing.orderNo.isNotEmpty)
          ? existing.orderNo
          : 'ORD-${100 + prov.invoices.length + 1}',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final notesCtrl = TextEditingController(
      text: (existing != null && existing.notes.isNotEmpty)
          ? existing.notes
          : (ar ? 'شكراً لتعاملكم معنا' : 'Thank you for your business'),
    );
    final termsCtrl = TextEditingController(
      text: (existing != null && existing.terms.isNotEmpty)
          ? existing.terms
          : (ar ? 'الدفع خلال 7 أيام' : 'Payment within 7 days'),
    );
    final defaultIban = prov.banks.isNotEmpty ? prov.banks.first.accountNumber : '';
    final ibanCtrl = TextEditingController(
      text: (existing != null && existing.iban.isNotEmpty) ? existing.iban : defaultIban,
    );
    final gDiscCtrl = TextEditingController(text: existing != null ? existing.discount.toString() : '0');
    final shipCtrl = TextEditingController(text: existing != null ? existing.shipping.toString() : '0');
    final paidCtrl = TextEditingController(text: existing != null ? existing.paid.toString() : '0');

    var status = existing?.status ?? InvoiceStatus.pending;
    var payMethod = _normalizePayMethod(existing?.paymentMethod ?? 'تحويل بنكي');
    final rawCur = existing?.currency ?? prov.settings.currency;
    var currency = kAllSupportedCurrencies.contains(rawCur) ? rawCur : 'SAR';
    var issueDate = existing?.date ?? DateTime.now();
    var dueDate = existing?.dueDate ?? issueDate.add(const Duration(days: 7));

    final List<_DraftInvoiceItem> draftItems = existing != null && existing.items.isNotEmpty
        ? existing.items
            .map((it) => _DraftInvoiceItem(
                  sku: it.sku,
                  name: it.name,
                  unit: _normalizeUnit(it.unit),
                  qty: it.qty,
                  price: it.price,
                  disc: it.disc,
                  vat: it.vat,
                ))
            .toList()
        : [
            _DraftInvoiceItem(
              sku: prov.products.isNotEmpty ? prov.products.first.sku : 'SRV-001',
              name: existing?.description.isNotEmpty == true
                  ? existing!.description
                  : (prov.products.isNotEmpty
                      ? prov.products.first.name
                      : (ar ? 'خدمات محاسبية واستشارية' : 'Accounting & Supply Service')),
              unit: 'حبة',
              qty: 1,
              price: existing?.subtotal ?? (prov.products.isNotEmpty ? prov.products.first.price : 0.0),
              disc: 0,
              vat: 15,
            ),
          ];

    final invoiceNumber = existing?.id ?? 'INV-${1000 + prov.invoices.length + 1}';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final sub = draftItems.fold(0.0, (s, it) => s + it.lineTotal);
          final vat = draftItems.fold(0.0, (s, it) => s + it.lineVat);
          final gDisc = double.tryParse(gDiscCtrl.text) ?? 0.0;
          final ship = double.tryParse(shipCtrl.text) ?? 0.0;
          final paid = double.tryParse(paidCtrl.text) ?? 0.0;
          final total = (sub - gDisc + ship + vat).clamp(0.0, double.infinity);
          final remain = (total - paid).clamp(0.0, double.infinity);

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppStrings.t(existing == null ? 'add_invoice' : 'edit_invoice', ar),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),

                  // رقم الفاتورة والطلب والتواريخ
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${ar ? 'رقم الفاتورة' : 'Invoice'}: $invoiceNumber',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: orderCtrl,
                                  decoration: InputDecoration(labelText: ar ? 'رقم الطلب' : 'Order No'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final d = await showDatePicker(
                                      context: ctx,
                                      initialDate: issueDate,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2035),
                                    );
                                    if (d != null) setModalState(() => issueDate = d);
                                  },
                                  child: InputDecorator(
                                    decoration: InputDecoration(labelText: ar ? 'تاريخ الإصدار' : 'Issue Date'),
                                    child: Text(DateFormat('yyyy-MM-dd').format(issueDate)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final d = await showDatePicker(
                                      context: ctx,
                                      initialDate: dueDate,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2035),
                                    );
                                    if (d != null) setModalState(() => dueDate = d);
                                  },
                                  child: InputDecorator(
                                    decoration: InputDecoration(labelText: AppStrings.t('due_date', ar)),
                                    child: Text(
                                      DateFormat('yyyy-MM-dd').format(dueDate),
                                      style: TextStyle(
                                        color: dueDate.isBefore(DateTime.now()) ? AppTheme.dangerRed : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // العميل
                  if (prov.customers.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      value: prov.customers.any((c) => c.id == selectedCustomerId) ? selectedCustomerId : null,
                      decoration: InputDecoration(labelText: AppStrings.t('customers', ar)),
                      items: prov.customers
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                          .toList(),
                      onChanged: (cid) {
                        if (cid == null) return;
                        final m = prov.customers.firstWhere((c) => c.id == cid);
                        setModalState(() {
                          selectedCustomerId = m.id;
                          clientCtrl.text = m.name;
                          phoneCtrl.text = m.phone;
                          vatCtrl.text = m.vatNumber;
                          addressCtrl.text = m.address;
                          emailCtrl.text = m.email;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: clientCtrl, decoration: InputDecoration(labelText: AppStrings.t('client', ar))),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(labelText: AppStrings.t('phone', ar)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: vatCtrl,
                          decoration: InputDecoration(labelText: ar ? 'الرقم الضريبي للعميل' : 'Customer VAT No'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: addressCtrl,
                          decoration: InputDecoration(labelText: AppStrings.t('address', ar)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(labelText: AppStrings.t('email', ar)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // الأصناف
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        ar ? 'الأصناف (${draftItems.length})' : 'Line Items (${draftItems.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      TextButton.icon(
                        onPressed: () => setModalState(
                          () => draftItems.add(_DraftInvoiceItem(sku: 'SKU-00${draftItems.length + 1}')),
                        ),
                        icon: const Icon(Icons.add),
                        label: Text(ar ? 'إضافة صنف' : 'Add Item'),
                      ),
                    ],
                  ),
                  ...draftItems.asMap().entries.map((e) {
                    final i = e.key;
                    final it = e.value;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            if (prov.products.isNotEmpty) ...[
                              DropdownButtonFormField<String>(
                                value: null,
                                decoration: InputDecoration(
                                  labelText: ar ? 'اختيار من المخزون (اختياري)' : 'Pick from Inventory (Optional)',
                                  isDense: true,
                                ),
                                items: prov.products
                                    .map((p) => DropdownMenuItem(
                                          value: p.id,
                                          child: Text('${p.name} (${p.price.toStringAsFixed(0)} $currency)'),
                                        ))
                                    .toList(),
                                onChanged: (pid) {
                                  if (pid == null) return;
                                  final prod = prov.products.firstWhere((p) => p.id == pid);
                                  setModalState(() {
                                    it.skuCtrl.text = prod.sku;
                                    it.nameCtrl.text = prod.name;
                                    it.priceCtrl.text = prod.price.toString();
                                  });
                                },
                              ),
                              const SizedBox(height: 8),
                            ],
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: it.skuCtrl,
                                    decoration: const InputDecoration(labelText: 'SKU'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: it.nameCtrl,
                                    decoration: InputDecoration(labelText: ar ? 'اسم الصنف' : 'Item'),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed),
                                  onPressed: draftItems.length > 1
                                      ? () => setModalState(() {
                                            final removed = draftItems.removeAt(i);
                                            removed.dispose();
                                          })
                                      : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: _unitKeys.contains(it.unit) ? it.unit : 'حبة',
                                    items: _unitKeys
                                        .map((u) => DropdownMenuItem(value: u, child: Text(_unitLabel(u, ar))))
                                        .toList(),
                                    onChanged: (v) => setModalState(() => it.unit = v ?? 'حبة'),
                                    decoration: InputDecoration(labelText: ar ? 'الوحدة' : 'Unit'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: it.qtyCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setModalState(() {}),
                                    decoration: InputDecoration(labelText: AppStrings.t('qty', ar)),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: it.priceCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setModalState(() {}),
                                    decoration: InputDecoration(labelText: AppStrings.t('price', ar)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: it.discCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setModalState(() {}),
                                    decoration: InputDecoration(labelText: ar ? 'خصم %' : 'Disc %'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: it.vatCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setModalState(() {}),
                                    decoration: InputDecoration(labelText: ar ? 'ضريبة %' : 'VAT %'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      (it.lineTotal + it.lineVat).toStringAsFixed(2),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  TextField(controller: descCtrl, decoration: InputDecoration(labelText: AppStrings.t('reason', ar))),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: gDiscCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(labelText: ar ? 'الخصم العام' : 'General Discount'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: shipCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(labelText: ar ? 'الشحن' : 'Shipping'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: paidCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(labelText: AppStrings.t('paid_amount', ar)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _payMethodKeys.contains(payMethod) ? payMethod : _payMethodKeys.first,
                          items: _payMethodKeys
                              .map((m) => DropdownMenuItem(value: m, child: Text(_payMethodLabel(m, ar))))
                              .toList(),
                          onChanged: (v) => setModalState(() => payMethod = v ?? payMethod),
                          decoration: InputDecoration(labelText: AppStrings.t('payment_method', ar)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<InvoiceStatus>(
                          value: status,
                          items: InvoiceStatus.values
                              .map((s) => DropdownMenuItem(value: s, child: Text(AppStrings.t(s.name, ar))))
                              .toList(),
                          onChanged: (v) => setModalState(() => status = v ?? InvoiceStatus.pending),
                          decoration: InputDecoration(labelText: AppStrings.t('status', ar)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: currency,
                          items: kAllSupportedCurrencies
                              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                              .toList(),
                          onChanged: (v) => setModalState(() => currency = v ?? currency),
                          decoration: InputDecoration(labelText: AppStrings.t('currency', ar)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: ibanCtrl, decoration: const InputDecoration(labelText: 'IBAN / Bank')),
                  const SizedBox(height: 10),
                  TextField(controller: notesCtrl, decoration: InputDecoration(labelText: AppStrings.t('notes', ar))),
                  const SizedBox(height: 10),
                  TextField(controller: termsCtrl, decoration: InputDecoration(labelText: AppStrings.t('terms', ar))),
                  const SizedBox(height: 12),
                  Card(
                    color: AppTheme.primaryEmerald.withValues(alpha: 0.08),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(AppStrings.t('subtotal', ar)),
                            Text('${sub.toStringAsFixed(2)} $currency'),
                          ]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(ar ? 'الضريبة' : 'VAT'),
                            Text('${vat.toStringAsFixed(2)} $currency'),
                          ]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(ar ? 'الخصم + الشحن' : 'Disc + Ship'),
                            Text('${(-gDisc + ship).toStringAsFixed(2)} $currency'),
                          ]),
                          const Divider(),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(AppStrings.t('total', ar), style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${total.toStringAsFixed(2)} $currency', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          ]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(AppStrings.t('paid_amount', ar), style: const TextStyle(color: AppTheme.successGreen)),
                            Text('${paid.toStringAsFixed(2)} $currency', style: const TextStyle(color: AppTheme.successGreen, fontWeight: FontWeight.w700)),
                          ]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(AppStrings.t('remaining_amount', ar), style: const TextStyle(color: AppTheme.dangerRed, fontWeight: FontWeight.w700)),
                            Text('${remain.toStringAsFixed(2)} $currency', style: const TextStyle(color: AppTheme.dangerRed, fontWeight: FontWeight.w700)),
                          ]),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                    onPressed: () async {
                      if (clientCtrl.text.trim().isEmpty || sub <= 0) return;
                      final modelItems = draftItems.map((d) => d.toModel()).toList();
                      final cleanDesc = descCtrl.text.trim().isNotEmpty
                          ? descCtrl.text.trim()
                          : modelItems.map((m) => m.name).where((n) => n.isNotEmpty).join(' · ');

                      final inv = Invoice.create(
                        id: invoiceNumber,
                        customerId: selectedCustomerId,
                        customerName: clientCtrl.text.trim(),
                        customerPhone: phoneCtrl.text.trim(),
                        customerVat: vatCtrl.text.trim(),
                        customerAddress: addressCtrl.text.trim(),
                        customerEmail: emailCtrl.text.trim(),
                        description: cleanDesc,
                        orderNo: orderCtrl.text.trim(),
                        paymentMethod: payMethod,
                        currency: currency,
                        notes: notesCtrl.text.trim(),
                        terms: termsCtrl.text.trim(),
                        iban: ibanCtrl.text.trim(),
                        subtotal: sub,
                        discount: gDisc,
                        shipping: ship,
                        paid: status == InvoiceStatus.paid && paid == 0 ? total : paid,
                        cogs: existing?.cogs ?? 0.0,
                        status: status,
                        date: issueDate,
                        dueDate: dueDate,
                        items: modelItems,
                      );
                      await prov.addOrUpdateInvoice(inv, isEdit: existing != null);
                      if (ctx.mounted) Navigator.pop(ctx);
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
      clientCtrl.dispose();
      phoneCtrl.dispose();
      vatCtrl.dispose();
      addressCtrl.dispose();
      emailCtrl.dispose();
      orderCtrl.dispose();
      descCtrl.dispose();
      notesCtrl.dispose();
      termsCtrl.dispose();
      ibanCtrl.dispose();
      gDiscCtrl.dispose();
      shipCtrl.dispose();
      paidCtrl.dispose();
      for (final d in draftItems) {
        d.dispose();
      }
    });
  }

  void _confirmDelete(BuildContext context, AppProvider prov, bool ar, String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.t('confirm_delete', ar)),
        content: Text(AppStrings.t('confirm_delete_msg', ar)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () {
              prov.deleteInvoice(id);
              Navigator.pop(ctx);
            },
            child: Text(AppStrings.t('delete', ar)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteAll(BuildContext context, AppProvider prov, bool ar) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.t('delete_all', ar)),
        content: Text(AppStrings.t('confirm_delete_msg', ar)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () {
              prov.deleteAllInvoices();
              Navigator.pop(ctx);
            },
            child: Text(AppStrings.t('delete_all', ar)),
          ),
        ],
      ),
    );
  }
}
