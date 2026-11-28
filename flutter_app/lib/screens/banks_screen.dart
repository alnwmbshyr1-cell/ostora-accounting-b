import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../theme/app_theme.dart';

class BanksScreen extends StatelessWidget {
  const BanksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          // Total Liquidity Hero Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primaryEmerald,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.t('total_liquidity', ar),
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  '${prov.totalCashAndBanks.toStringAsFixed(2)} $cur',
                  style: const TextStyle(color: AppTheme.accentGold, fontSize: 26, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    if (prov.banks.length >= 2)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.accentGold, foregroundColor: Colors.black87),
                        onPressed: () => _openTransferDialog(context, prov, ar, cur),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: Text(AppStrings.t('transfer_funds', ar), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                      ),
                      onPressed: () => _openAddBankDialog(context, prov, ar),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(AppStrings.t('add_bank', ar)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          ...prov.banks.map((b) {
            final isCash = b.id == 'cash';
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isCash ? AppTheme.accentGold.withValues(alpha: 0.16) : AppTheme.primaryEmerald,
                  borderRadius: BorderRadius.circular(20),
                  border: isCash ? Border.all(color: AppTheme.accentGold) : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            ar ? b.nameAr : b.nameEn,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isCash ? null : Colors.white,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.edit_rounded, color: isCash ? AppTheme.primaryEmerald : AppTheme.accentGold),
                              onPressed: () {
                                final ctrl = TextEditingController(text: b.balance.toString());
                                showDialog(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(ar ? b.nameAr : b.nameEn),
                                    content: TextField(
                                      controller: ctrl,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(labelText: AppStrings.t('amount', ar)),
                                    ),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
                                      FilledButton(
                                        onPressed: () {
                                          prov.adjustBankBalance(b.id, double.tryParse(ctrl.text) ?? b.balance);
                                          Navigator.pop(ctx);
                                        },
                                        child: Text(AppStrings.t('save', ar)),
                                      ),
                                    ],
                                  ),
                                ).whenComplete(ctrl.dispose);
                              },
                            ),
                            if (!isCash && prov.banks.length > 1)
                              IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: isCash ? AppTheme.dangerRed : Colors.white70),
                                onPressed: () => prov.deleteBankAccount(b.id),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      b.accountNumber,
                      style: TextStyle(
                        fontSize: 12,
                        color: isCash ? Theme.of(context).hintColor : Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${b.balance.toStringAsFixed(2)} $cur',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: isCash ? AppTheme.primaryEmerald : AppTheme.accentGold,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddBankDialog(context, prov, ar),
        icon: const Icon(Icons.account_balance_rounded),
        label: Text(AppStrings.t('add_bank', ar)),
      ),
    );
  }

  void _openAddBankDialog(BuildContext context, AppProvider prov, bool ar) {
    final nameArCtrl = TextEditingController();
    final nameEnCtrl = TextEditingController();
    final accCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.t('add_bank', ar)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameArCtrl, decoration: InputDecoration(labelText: ar ? 'اسم الحساب (عربي)' : 'Account Name (AR)')),
              const SizedBox(height: 8),
              TextField(controller: nameEnCtrl, decoration: InputDecoration(labelText: ar ? 'اسم الحساب (إنجليزي)' : 'Account Name (EN)')),
              const SizedBox(height: 8),
              TextField(controller: accCtrl, decoration: const InputDecoration(labelText: 'IBAN / Account #')),
              const SizedBox(height: 8),
              TextField(controller: balCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('amount', ar))),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
            onPressed: () async {
              final nAr = nameArCtrl.text.trim();
              final nEn = nameEnCtrl.text.trim();
              if (nAr.isEmpty && nEn.isEmpty) return;
              await prov.addBankAccount(BankAccount(
                id: 'bank-${DateTime.now().millisecondsSinceEpoch % 100000}',
                nameAr: nAr.isNotEmpty ? nAr : nEn,
                nameEn: nEn.isNotEmpty ? nEn : nAr,
                accountNumber: accCtrl.text.trim(),
                balance: double.tryParse(balCtrl.text) ?? 0.0,
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(AppStrings.t('save', ar)),
          ),
        ],
      ),
    ).whenComplete(() {
      nameArCtrl.dispose();
      nameEnCtrl.dispose();
      accCtrl.dispose();
      balCtrl.dispose();
    });
  }

  void _openTransferDialog(BuildContext context, AppProvider prov, bool ar, String cur) {
    String fromId = prov.banks.first.id;
    String toId = prov.banks.length > 1 ? prov.banks[1].id : prov.banks.first.id;
    final amtCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(AppStrings.t('transfer_funds', ar)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: fromId,
                decoration: InputDecoration(labelText: AppStrings.t('from_account', ar)),
                items: prov.banks.map((b) => DropdownMenuItem(value: b.id, child: Text('${ar ? b.nameAr : b.nameEn} (${b.balance.toStringAsFixed(0)})'))).toList(),
                onChanged: (v) => setDlgState(() => fromId = v ?? fromId),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: toId,
                decoration: InputDecoration(labelText: AppStrings.t('to_account', ar)),
                items: prov.banks.map((b) => DropdownMenuItem(value: b.id, child: Text('${ar ? b.nameAr : b.nameEn} (${b.balance.toStringAsFixed(0)})'))).toList(),
                onChanged: (v) => setDlgState(() => toId = v ?? toId),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${AppStrings.t('amount', ar)} ($cur)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.t('cancel', ar))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text) ?? 0.0;
                final ok = await prov.transferBetweenBanks(fromId, toId, amt);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? (ar ? 'تم التحويل وتقييد القيد المحاسبي' : 'Transfer & ledger entry posted')
                            : (ar ? 'تعذر التحويل — تأكد من الرصيد والحسابين' : 'Transfer failed — check balance & accounts'),
                      ),
                    ),
                  );
                }
              },
              child: Text(AppStrings.t('save', ar)),
            ),
          ],
        ),
      ),
    ).whenComplete(amtCtrl.dispose);
  }
}
