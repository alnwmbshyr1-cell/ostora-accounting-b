import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/health_score_ring.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(String route) onNavigate;

  const DashboardScreen({super.key, required this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _fabOpen = false;

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
        children: [
          // Hero Financial Health Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primaryEmerald,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                HealthScoreRing(
                  score: prov.healthScore,
                  label: AppStrings.t('health_score', ar),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prov.settings.companyName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${AppStrings.t('net_profit', ar)}: ${prov.netProfit.toStringAsFixed(0)} $cur',
                        style: const TextStyle(
                          color: AppTheme.accentGold,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${AppStrings.t('total_liquidity', ar)}: ${prov.totalCashAndBanks.toStringAsFixed(0)} $cur',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            backgroundColor: Colors.white.withValues(alpha: 0.14),
                            side: BorderSide.none,
                            label: Text(
                              AppStrings.t('ai_analytics', ar),
                              style: const TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            onPressed: () => widget.onNavigate('ai_analytics'),
                          ),
                          ActionChip(
                            backgroundColor: AppTheme.accentGold.withValues(alpha: 0.22),
                            side: BorderSide.none,
                            label: Text(
                              '${prov.trialDaysRemaining} ${AppStrings.t('days', ar)}',
                              style: const TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            onPressed: () => widget.onNavigate('subscription'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KPI Grid Cards
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.55,
            children: [
              _kpiCard(
                context,
                AppStrings.t('total_sales', ar),
                '${prov.totalSales.toStringAsFixed(0)} $cur',
                Icons.trending_up_rounded,
                AppTheme.primaryEmerald,
                () => widget.onNavigate('invoices'),
              ),
              _kpiCard(
                context,
                AppStrings.t('customer_debt', ar),
                '${prov.totalCustomerDebt.toStringAsFixed(0)} $cur',
                Icons.people_alt_rounded,
                AppTheme.warningAmber,
                () => widget.onNavigate('customers'),
              ),
              _kpiCard(
                context,
                AppStrings.t('supplier_debt', ar),
                '${prov.totalSupplierDebt.toStringAsFixed(0)} $cur',
                Icons.local_shipping_rounded,
                AppTheme.dangerRed,
                () => widget.onNavigate('suppliers'),
              ),
              _kpiCard(
                context,
                AppStrings.t('stock_value', ar),
                '${prov.totalStockValue.toStringAsFixed(0)} $cur',
                Icons.inventory_2_rounded,
                AppTheme.accentGold,
                () => widget.onNavigate('inventory'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Collection Progress & Ratios Bar
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppStrings.t('collection_rate', ar),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${prov.collectionRatePct.toStringAsFixed(1)}%',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primaryEmerald),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (prov.collectionRatePct / 100).clamp(0.0, 1.0),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                    backgroundColor: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                    valueColor: const AlwaysStoppedAnimation(AppTheme.primaryEmerald),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${AppStrings.t('collected', ar)}: ${prov.totalCollectedInvoices.toStringAsFixed(0)} $cur',
                        style: const TextStyle(fontSize: 11, color: AppTheme.successGreen, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${AppStrings.t('remaining_amount', ar)}: ${prov.totalRemainingReceivables.toStringAsFixed(0)} $cur',
                        style: const TextStyle(fontSize: 11, color: AppTheme.dangerRed, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Quick Actions Row
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.t('quick_actions', ar),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => widget.onNavigate('invoices'),
                        icon: const Icon(Icons.receipt_long_rounded, size: 16),
                        label: Text(AppStrings.t('add_invoice', ar), style: const TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => widget.onNavigate('vouchers'),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: Text(AppStrings.t('add_voucher', ar), style: const TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => widget.onNavigate('expenses'),
                        icon: const Icon(Icons.money_off_rounded, size: 16),
                        label: Text(AppStrings.t('add_expense', ar), style: const TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => widget.onNavigate('journals'),
                        icon: const Icon(Icons.menu_book_rounded, size: 16),
                        label: Text(AppStrings.t('add_journal', ar), style: const TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => widget.onNavigate('banks'),
                        icon: const Icon(Icons.account_balance_rounded, size: 16),
                        label: Text(AppStrings.t('banks', ar), style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (prov.smartAlerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: AppTheme.accentGold, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          AppStrings.t('smart_alerts', ar),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...prov.smartAlerts.take(2).map(
                          (al) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(ar ? al.titleAr : al.titleEn, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            subtitle: Text(ar ? al.subtitleAr : al.subtitleEn, style: const TextStyle(fontSize: 11)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () => widget.onNavigate(al.actionRoute),
                                  child: Text(AppStrings.t('take_action', ar), style: const TextStyle(fontSize: 12)),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 16),
                                  onPressed: () => prov.dismissAlert(al.id),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),

          // Recent Invoices Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.t('recent_invoices', ar),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () => widget.onNavigate('invoices'),
                child: Text(AppStrings.t('all', ar)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (prov.invoices.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(AppStrings.t('no_data', ar))),
              ),
            )
          else
            ...prov.invoices.take(5).map((inv) {
              final invCur = inv.currency.isNotEmpty ? inv.currency : cur;
              final statusColor = inv.status == InvoiceStatus.paid
                  ? AppTheme.successGreen
                  : inv.status == InvoiceStatus.overdue
                      ? AppTheme.dangerRed
                      : AppTheme.warningAmber;
              final rem = inv.status == InvoiceStatus.paid ? 0.0 : inv.remaining;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    onTap: () => widget.onNavigate('invoices'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(inv.customerName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${inv.id} · ${AppStrings.t(inv.status.name, ar)}${rem > 0.01 ? ' · ${AppStrings.t('remaining_amount', ar)}: ${rem.toStringAsFixed(0)} $invCur' : ''}',
                    ),
                    trailing: Text(
                      '${inv.total.toStringAsFixed(2)} $invCur',
                      style: TextStyle(fontWeight: FontWeight.w800, color: statusColor),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_fabOpen) ...[
            _miniAction(Icons.receipt_long_rounded, AppStrings.t('add_invoice', ar), () {
              setState(() => _fabOpen = false);
              widget.onNavigate('invoices');
            }),
            const SizedBox(height: 8),
            _miniAction(Icons.money_off_rounded, AppStrings.t('add_expense', ar), () {
              setState(() => _fabOpen = false);
              widget.onNavigate('expenses');
            }),
            const SizedBox(height: 8),
            _miniAction(Icons.menu_book_rounded, AppStrings.t('add_journal', ar), () {
              setState(() => _fabOpen = false);
              widget.onNavigate('journals');
            }),
            const SizedBox(height: 10),
          ],
          FloatingActionButton.extended(
            onPressed: () => setState(() => _fabOpen = !_fabOpen),
            backgroundColor: AppTheme.accentGold,
            foregroundColor: Colors.black87,
            icon: Icon(_fabOpen ? Icons.close_rounded : Icons.bolt_rounded),
            label: Text(AppStrings.t('quick_actions', ar), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _miniAction(IconData icon, String label, VoidCallback onTap) {
    return FloatingActionButton.small(
      heroTag: label,
      onPressed: onTap,
      tooltip: label,
      backgroundColor: AppTheme.primaryEmerald,
      foregroundColor: Colors.white,
      child: Icon(icon, size: 18),
    );
  }

  Widget _kpiCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                    ),
                  ),
                  Icon(icon, color: color, size: 20),
                ],
              ),
              Text(
                value,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
