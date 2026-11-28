import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_provider.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_theme.dart';

class EmployeesScreen extends StatelessWidget {
  const EmployeesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AppProvider>();
    final ar = prov.isAr;
    final cur = prov.settings.currency;
    final dayFmt = DateFormat('yyyy-MM-dd');
    final totalPayroll = prov.employees.fold(0.0, (s, e) => s + e.salary);

    return Scaffold(
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _kpi(context, AppStrings.t('employees', ar), '${prov.employees.length}', AppTheme.primaryEmerald),
                const SizedBox(width: 8),
                _kpi(context, ar ? 'إجمالي الرواتب' : 'Monthly Payroll', '${totalPayroll.toStringAsFixed(0)} $cur', AppTheme.accentGold),
                if (prov.employees.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: Text(AppStrings.t('run_payroll', ar)),
                          content: Text(
                            ar
                                ? 'سيتم صرف رواتب ${prov.employees.length} موظف بإجمالي ${totalPayroll.toStringAsFixed(2)} $cur وتسجيل قيد محاسبي متوازن.'
                                : 'Disburse salaries for ${prov.employees.length} employees totaling ${totalPayroll.toStringAsFixed(2)} $cur with a balanced journal entry?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dCtx, false),
                              child: Text(AppStrings.t('cancel', ar)),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                              onPressed: () => Navigator.pop(dCtx, true),
                              child: Text(AppStrings.t('run_payroll', ar)),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        final paid = await prov.payAllSalaries();
                        if (context.mounted && paid > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ar
                                    ? 'تم صرف مسير الرواتب (${paid.toStringAsFixed(2)} $cur)'
                                    : 'Payroll disbursed (${paid.toStringAsFixed(2)} $cur)',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.payments_rounded, size: 18),
                    label: Text(AppStrings.t('run_payroll', ar)),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: prov.employees.isEmpty
                ? Center(child: Text(AppStrings.t('no_data', ar)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: prov.employees.length,
                    itemBuilder: (_, idx) {
                      final e = prov.employees[idx];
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
                                      backgroundColor: AppTheme.accentGold.withValues(alpha: 0.2),
                                      child: const Icon(Icons.badge_rounded, color: AppTheme.primaryEmerald),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                          Text('${e.role} · ${e.phone}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                                          if (e.lastPaidDate != null)
                                            Text(
                                              '${ar ? 'آخر صرف' : 'Last paid'}: ${dayFmt.format(e.lastPaidDate!)}',
                                              style: const TextStyle(fontSize: 11, color: AppTheme.successGreen, fontWeight: FontWeight.w600),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text('${e.salary.toStringAsFixed(0)} $cur', style: const TextStyle(fontWeight: FontWeight.w800)),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                                      onPressed: () async {
                                        await prov.payEmployeeSalary(e.id);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('${AppStrings.t('pay_salary', ar)}: ${e.name}')),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.payments_rounded, size: 18),
                                      label: Text(AppStrings.t('pay_salary', ar)),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      icon: const Icon(Icons.chat_rounded, color: Colors.green),
                                      onPressed: () {
                                        final msg = ar
                                            ? 'مرحباً ${e.name}، تم تحويل راتبك الشهري بمبلغ ${e.salary.toStringAsFixed(2)} $cur من ${prov.settings.companyName}.'
                                            : 'Hi ${e.name}, your monthly salary of ${e.salary.toStringAsFixed(2)} $cur has been transferred from ${prov.settings.companyName}.';
                                        WhatsAppService.sendWhatsApp(phone: e.phone, message: msg);
                                      },
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _openForm(context, prov, ar, existing: e),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.dangerRed),
                                      onPressed: () => prov.deleteEmployee(e.id),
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
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(AppStrings.t('add_employee', ar)),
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

  void _openForm(BuildContext context, AppProvider prov, bool ar, {Employee? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final salaryCtrl = TextEditingController(text: existing != null ? existing.salary.toString() : '');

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
                existing == null ? AppStrings.t('add_employee', ar) : AppStrings.t('edit', ar),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: AppStrings.t('full_name', ar))),
              const SizedBox(height: 10),
              TextField(controller: roleCtrl, decoration: InputDecoration(labelText: AppStrings.t('role', ar))),
              const SizedBox(height: 10),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: AppStrings.t('phone', ar))),
              const SizedBox(height: 10),
              TextField(controller: salaryCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: AppStrings.t('salary', ar))),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  prov.saveEmployee(
                    Employee(
                      id: existing?.id ?? 'E-${10 + prov.employees.length + 1}',
                      name: nameCtrl.text.trim(),
                      role: roleCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      salary: double.tryParse(salaryCtrl.text) ?? 0.0,
                      lastPaidDate: existing?.lastPaidDate,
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
      roleCtrl.dispose();
      phoneCtrl.dispose();
      salaryCtrl.dispose();
    });
  }
}
