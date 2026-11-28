import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../theme/app_theme.dart';

class _DraftJournalLine {
  final TextEditingController accCtrl;
  final TextEditingController debitCtrl;
  final TextEditingController creditCtrl;

  _DraftJournalLine({
    String account = '',
    double debit = 0,
    double credit = 0,
  })  : accCtrl = TextEditingController(text: account),
        debitCtrl = TextEditingController(text: debit > 0 ? debit.toString() : '0'),
        creditCtrl = TextEditingController(text: credit > 0 ? credit.toString() : '0');

  double get debit => double.tryParse(debitCtrl.text) ?? 0.0;
  double get credit => double.tryParse(creditCtrl.text) ?? 0.0;

  void dispose() {
    accCtrl.dispose();
    debitCtrl.dispose();
    creditCtrl.dispose();
  }
}

class JournalsScreen extends StatefulWidget {
  const JournalsScreen({super.key});

  @override
  State<JournalsScreen> createState() => _JournalsScreenState();
}

class _JournalsScreenState extends State<JournalsScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;
    final dayFmt = DateFormat('yyyy-MM-dd');

    final totalD = prov.journals.fold(0.0, (s, j) => s + j.totalDebit);
    final totalC = prov.journals.fold(0.0, (s, j) => s + j.totalCredit);
    final allBalanced = (totalD - totalC).abs() < 0.01;

    final q = _search.trim().toLowerCase();
    final visible = prov.journals.where((j) {
      if (q.isEmpty) return true;
      return j.id.toLowerCase().contains(q) ||
          j.reference.toLowerCase().contains(q) ||
          j.description.toLowerCase().contains(q) ||
          j.lines.any((l) => l.account.toLowerCase().contains(q));
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('journals', ar), '${prov.journals.length}', AppTheme.primaryEmerald),
                const SizedBox(width: 8),
                _kpi(context, AppStrings.t('debit', ar), '${totalD.toStringAsFixed(0)} $cur', AppTheme.successGreen),
                const SizedBox(width: 8),
                _kpi(context, AppStrings.t('credit', ar), '${totalC.toStringAsFixed(0)} $cur', AppTheme.dangerRed),
                const SizedBox(width: 8),
                _kpi(
                  context,
                  AppStrings.t('trial_balance', ar),
                  allBalanced ? AppStrings.t('balanced', ar) : '!',
                  allBalanced ? AppTheme.successGreen : AppTheme.warningAmber,
                ),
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
                      final j = visible[idx];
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
                                    Text('${j.id} · ${j.reference} · ${dayFmt.format(j.date)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined, size: 20),
                                          onPressed: () => _openForm(context, prov, ar, existing: j),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed, size: 20),
                                          onPressed: () => prov.deleteJournal(j.id),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Text(j.description, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                const Divider(height: 16),
                                ...j.lines.map((l) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 3),
                                      child: Row(
                                        children: [
                                          Expanded(flex: 3, child: Text(l.account, style: const TextStyle(fontSize: 13))),
                                          Expanded(
                                            child: Text(
                                              l.debit > 0 ? l.debit.toStringAsFixed(0) : '-',
                                              textAlign: TextAlign.end,
                                              style: const TextStyle(color: AppTheme.successGreen, fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              l.credit > 0 ? l.credit.toStringAsFixed(0) : '-',
                                              textAlign: TextAlign.end,
                                              style: const TextStyle(color: AppTheme.dangerRed, fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )),
                                const Divider(height: 16),
                                Text(
                                  '${AppStrings.t('debit', ar)}: ${j.totalDebit.toStringAsFixed(2)} $cur  |  ${AppStrings.t('credit', ar)}: ${j.totalCredit.toStringAsFixed(2)} $cur',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
        label: Text(AppStrings.t('add_journal', ar)),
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

  void _openForm(BuildContext context, AppProvider prov, bool ar, {JournalEntry? existing}) {
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final refCtrl = TextEditingController(text: existing?.reference ?? 'MANUAL');
    final List<_DraftJournalLine> draftLines = existing != null && existing.lines.isNotEmpty
        ? existing.lines.map((l) => _DraftJournalLine(account: l.account, debit: l.debit, credit: l.credit)).toList()
        : [
            _DraftJournalLine(account: '1010 - Cash / Bank', debit: 0, credit: 0),
            _DraftJournalLine(account: '4010 - Sales Revenue', debit: 0, credit: 0),
          ];
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final sumD = draftLines.fold(0.0, (s, l) => s + l.debit);
          final sumC = draftLines.fold(0.0, (s, l) => s + l.credit);
          final balanced = sumD > 0 && (sumD - sumC).abs() < 0.01;

          void applyTemplate(String desc, String ref, List<_DraftJournalLine> nextLines) {
            final old = List<_DraftJournalLine>.from(draftLines);
            setModalState(() {
              descCtrl.text = desc;
              refCtrl.text = ref;
              draftLines
                ..clear()
                ..addAll(nextLines);
              errorMsg = null;
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              for (final l in old) {
                l.dispose();
              }
            });
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(AppStrings.t('add_journal', ar), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      TextButton.icon(
                        onPressed: () => setModalState(() => draftLines.add(_DraftJournalLine())),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(AppStrings.t('add_line', ar)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (existing == null) ...[
                    Text(
                      AppStrings.t('quick_templates', ar),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Theme.of(context).hintColor),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            label: Text(AppStrings.t('tpl_payroll', ar), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => applyTemplate(
                              ar ? 'إثبات رواتب مستحقة نهاية الشهر' : 'Monthly accrued salaries',
                              'PAYROLL',
                              [
                                _DraftJournalLine(account: ar ? '5030 - الرواتب والأجور' : '5030 - Salaries & Wages', debit: 10000, credit: 0),
                                _DraftJournalLine(account: ar ? '2030 - رواتب مستحقة' : '2030 - Accrued Salaries', debit: 0, credit: 10000),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            label: Text(AppStrings.t('tpl_depreciation', ar), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => applyTemplate(
                              ar ? 'قيد إهلاك الأصول الثابتة الشهري' : 'Monthly fixed assets depreciation',
                              'DEP',
                              [
                                _DraftJournalLine(account: ar ? '5060 - مصروف الإهلاك' : '5060 - Depreciation Expense', debit: 2500, credit: 0),
                                _DraftJournalLine(account: ar ? '1090 - مجمع الإهلاك' : '1090 - Accumulated Depreciation', debit: 0, credit: 2500),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            label: Text(AppStrings.t('tpl_prepaid', ar), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => applyTemplate(
                              ar ? 'إطفاء مصروف الإيجار المدفوع مقدماً' : 'Prepaid rent amortization',
                              'PREPAID',
                              [
                                _DraftJournalLine(account: ar ? '5040 - مصروف الإيجار' : '5040 - Rent Expense', debit: 5000, credit: 0),
                                _DraftJournalLine(account: ar ? '1060 - مصروفات مدفوعة مقدماً' : '1060 - Prepaid Expenses', debit: 0, credit: 5000),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            label: Text(AppStrings.t('tpl_capital', ar), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => applyTemplate(
                              ar ? 'إيداع زيادة رأس المال في البنك' : 'Owner capital injection to bank',
                              'CAP',
                              [
                                _DraftJournalLine(account: ar ? '1010 - النقدية والبنوك' : '1010 - Cash & Banks', debit: 50000, credit: 0),
                                _DraftJournalLine(account: ar ? '3010 - رأس المال' : '3010 - Owner Capital', debit: 0, credit: 50000),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(flex: 2, child: TextField(controller: descCtrl, decoration: InputDecoration(labelText: AppStrings.t('reason', ar)))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: refCtrl, decoration: InputDecoration(labelText: ar ? 'المرجع' : 'Ref'))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...draftLines.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final line = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: line.accCtrl,
                              decoration: InputDecoration(labelText: '${AppStrings.t('account', ar)} #${idx + 1}'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: line.debitCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => errorMsg = null),
                              decoration: InputDecoration(labelText: AppStrings.t('debit', ar)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: line.creditCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => errorMsg = null),
                              decoration: InputDecoration(labelText: AppStrings.t('credit', ar)),
                            ),
                          ),
                          if (draftLines.length > 2)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close_rounded, color: AppTheme.dangerRed, size: 18),
                              onPressed: () => setModalState(() {
                                final removed = draftLines.removeAt(idx);
                                removed.dispose();
                              }),
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (balanced ? AppTheme.successGreen : AppTheme.warningAmber).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${AppStrings.t('debit', ar)}: ${sumD.toStringAsFixed(2)} | ${AppStrings.t('credit', ar)}: ${sumC.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        if (!balanced && draftLines.length >= 2 && (sumD > 0 || sumC > 0))
                          TextButton(
                            onPressed: () {
                              final last = draftLines.last;
                              final otherD = draftLines.take(draftLines.length - 1).fold(0.0, (s, l) => s + l.debit);
                              final otherC = draftLines.take(draftLines.length - 1).fold(0.0, (s, l) => s + l.credit);
                              setModalState(() {
                                if (otherD > otherC) {
                                  last.debitCtrl.text = '0';
                                  last.creditCtrl.text = (otherD - otherC).toStringAsFixed(2);
                                } else {
                                  last.creditCtrl.text = '0';
                                  last.debitCtrl.text = (otherC - otherD).toStringAsFixed(2);
                                }
                              });
                            },
                            child: Text(AppStrings.t('auto_balance', ar), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          )
                        else
                          Text(
                            balanced ? AppStrings.t('balanced', ar) : '!',
                            style: TextStyle(fontWeight: FontWeight.w800, color: balanced ? AppTheme.successGreen : AppTheme.warningAmber),
                          ),
                      ],
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(errorMsg!, style: const TextStyle(color: AppTheme.dangerRed, fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                    onPressed: () {
                      final parsed = draftLines
                          .where((l) => l.accCtrl.text.trim().isNotEmpty && (l.debit > 0 || l.credit > 0))
                          .map((l) => JournalLine(account: l.accCtrl.text.trim(), debit: l.debit, credit: l.credit))
                          .toList();
                      final d = parsed.fold(0.0, (s, l) => s + l.debit);
                      final c = parsed.fold(0.0, (s, l) => s + l.credit);
                      if (parsed.length < 2 || d <= 0 || (d - c).abs() > 0.01) {
                        setModalState(() => errorMsg = AppStrings.t('unbalanced_error', ar));
                        return;
                      }
                      prov.saveJournal(
                        JournalEntry(
                          id: existing?.id ?? 'JRN-${700 + prov.journals.length + 1}',
                          reference: refCtrl.text.trim().isNotEmpty ? refCtrl.text.trim() : 'MANUAL',
                          description: descCtrl.text.trim(),
                          date: existing?.date ?? DateTime.now(),
                          lines: parsed,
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
      descCtrl.dispose();
      refCtrl.dispose();
      for (final l in draftLines) {
        l.dispose();
      }
    });
  }
}
