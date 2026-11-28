import React, { useEffect, useMemo, useState } from 'react';
import {
  Bell,
  Download,
  Edit2,
  FileImage,
  LayoutGrid,
  List,
  Plus,
  RefreshCw,
  Repeat,
  RotateCcw,
  Search,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import { strings } from '../data/translations';
import { getExpenseBaseAmount, getExpenseBaseHalalas } from '../domain/accounting';
import { fromHalalas, mulFxHalalas, toHalalas } from '../domain/halala';
import {
  CurrencyCode,
  ExpenseStatus,
  ExpenseType,
  PaymentMethodType,
  TaxTreatment,
} from '../types/erp';
import { DEFAULT_ENABLED_CURRENCIES, formatCurrency, getCurrencyMeta } from '../utils/currencies';
import { downloadTextFile } from '../utils/export';
import { compressImageToBase64 } from '../utils/image';
import { resolveEffectiveTaxRate } from '../utils/taxRegimes';
import { ScreenProps } from './types';

export const ExpensesScreen: React.FC<ScreenProps> = ({ store }) => {
  const { state, actions } = store;
  const isAr = state.settings.isArabic;
  const cur = state.settings.currency;
  const t = strings[isAr ? 'ar' : 'en'];

  const enabledCurrencies = Array.from(
    new Set<CurrencyCode>([cur, ...(state.settings.enabledCurrencies ?? DEFAULT_ENABLED_CURRENCIES)]),
  );
  const ratesMap = state.settings.exchangeRates ?? {};

  const [expSearch, setExpSearch] = useState('');
  const [catFilter, setCatFilter] = useState('all');
  const [branchFilter, setBranchFilter] = useState('all');
  const [typeFilter, setTypeFilter] = useState<'all' | ExpenseType>('all');
  const [statusFilter, setStatusFilter] = useState<'all' | ExpenseStatus>('all');
  const [viewMode, setViewMode] = useState<'table' | 'cards'>(() =>
    typeof window !== 'undefined' && window.innerWidth >= 1024 ? 'table' : 'cards',
  );
  const [expModal, setExpModal] = useState<{ open: boolean; editId?: string }>({ open: false });
  const [refreshingFx, setRefreshingFx] = useState(false);
  const [formError, setFormError] = useState('');

  const nextExpenseNumber = useMemo(() => {
    const nums = state.expenses
      .map((e) => {
        const m = (e.expenseNumber || e.id).match(/(\d+)$/);
        return m ? parseInt(m[1], 10) : 0;
      })
      .filter((n) => Number.isFinite(n));
    return `EXP-${new Date().getFullYear()}-${String(Math.max(900, ...nums) + 1).padStart(4, '0')}`;
  }, [state.expenses]);

  const defaultPurchaseTaxRate = state.settings.defaultPurchaseTaxRate ?? 15;
  const [expForm, setExpForm] = useState<{
    expenseNumber: string;
    date: string;
    expenseType: ExpenseType;
    title: string;
    category: string;
    beneficiary: string;
    branchId: string;
    costCenter: string;
    amount: string;
    taxRate: string;
    taxTreatment: TaxTreatment;
    vatInput: string;
    currency: CurrencyCode;
    exchangeRate: string;
    paymentMethod: PaymentMethodType;
    paidFromBankId: string;
    status: ExpenseStatus;
    attachmentBase64: string;
    notes: string;
    isRecurringMonthly: boolean;
    reminderDate: string;
  }>({
    expenseNumber: '',
    date: new Date().toISOString().slice(0, 10),
    expenseType: 'other',
    title: '',
    category: '',
    beneficiary: '',
    branchId: state.settings.defaultBranchId ?? state.branches[0]?.id ?? '',
    costCenter: 'CC-MAIN',
    amount: '',
    taxRate: String(defaultPurchaseTaxRate),
    taxTreatment: 'standard',
    vatInput: '',
    currency: cur,
    exchangeRate: '1',
    paymentMethod: 'cash',
    paidFromBankId: state.banks[0]?.id ?? 'cash',
    status: 'paid',
    attachmentBase64: '',
    notes: '',
    isRecurringMonthly: false,
    reminderDate: '',
  });

  // Sync exchange rate automatically when base rates update for new expenses
  useEffect(() => {
    if (!expModal.open || expModal.editId) return;
    if (expForm.currency === cur) {
      setExpForm((f) => (f.exchangeRate === '1' ? f : { ...f, exchangeRate: '1' }));
      return;
    }
    const latestRate = ratesMap[expForm.currency];
    if (latestRate && latestRate > 0) {
      setExpForm((f) => ({ ...f, exchangeRate: String(latestRate) }));
    }
  }, [expModal.open, expModal.editId, expForm.currency, cur, ratesMap]);

  const expenseTypeLabel = (type?: ExpenseType) => {
    switch (type) {
      case 'rent':
        return isAr ? 'إيجار' : 'Rent';
      case 'electricity':
        return isAr ? 'كهرباء ومرافق' : 'Electricity';
      case 'salaries':
        return isAr ? 'رواتب' : 'Salaries';
      case 'maintenance':
        return isAr ? 'صيانة' : 'Maintenance';
      case 'marketing':
        return isAr ? 'تسويق' : 'Marketing';
      default:
        return isAr ? 'أخرى' : 'Other';
    }
  };

  const statusBadge = (st?: ExpenseStatus) => {
    const s = st ?? 'paid';
    if (s === 'draft') {
      return {
        label: isAr ? 'مسودة' : 'Draft',
        cls: 'bg-slate-200/70 text-slate-700 dark:bg-slate-800 dark:text-slate-300',
      };
    }
    if (s === 'cancelled') {
      return {
        label: t.cancelled,
        cls: 'bg-red-500/15 text-red-700 dark:text-red-400',
      };
    }
    if (s === 'approved') {
      return {
        label: isAr ? 'معتمد' : 'Approved',
        cls: 'bg-amber-500/15 text-amber-700 dark:text-amber-300',
      };
    }
    return {
      label: isAr ? 'مدفوع' : 'Paid',
      cls: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
    };
  };

  const categories = Array.from(new Set(state.expenses.map((e) => e.category).filter(Boolean)));
  const q = expSearch.trim().toLowerCase();
  const visibleExpenses = state.expenses.filter((e) => {
    if (branchFilter !== 'all' && (e.branchId ?? '') !== branchFilter) return false;
    if (catFilter !== 'all' && e.category !== catFilter) return false;
    if (typeFilter !== 'all' && (e.expenseType ?? 'other') !== typeFilter) return false;
    if (statusFilter !== 'all' && (e.status ?? 'paid') !== statusFilter) return false;
    if (!q) return true;
    return (
      e.title.toLowerCase().includes(q) ||
      e.category.toLowerCase().includes(q) ||
      (e.expenseNumber ?? '').toLowerCase().includes(q) ||
      (e.beneficiary ?? '').toLowerCase().includes(q) ||
      (e.costCenter ?? '').toLowerCase().includes(q) ||
      e.id.toLowerCase().includes(q)
    );
  });

  const totalShown = fromHalalas(
    visibleExpenses.reduce((sumH, e) => sumH + getExpenseBaseHalalas(e), 0),
  );

  const expKpis = useMemo(() => {
    let totalH = 0;
    let paidH = 0;
    let vatInH = 0;
    let recurringCount = 0;
    for (const e of state.expenses) {
      if (e.status === 'cancelled') continue;
      const baseH = getExpenseBaseHalalas(e);
      totalH += baseH;
      if ((e.status ?? 'paid') === 'paid') paidH += baseH;
      if (e.vatInput && e.vatInput > 0) {
        vatInH += mulFxHalalas(toHalalas(e.vatInput), e.exchangeRate ?? 1);
      }
      if (e.isRecurringMonthly) recurringCount += 1;
    }
    return {
      total: fromHalalas(totalH),
      paid: fromHalalas(paidH),
      vatInput: fromHalalas(vatInH),
      recurringCount,
    };
  }, [state.expenses]);

  const bankLabel = (bankId: string) => {
    const found = state.banks.find((b) => b.id === bankId);
    if (!found) return bankId;
    return isAr ? found.nameAr : found.nameEn;
  };

  const parsedFx = parseFloat(expForm.exchangeRate);
  const activeFxRate =
    expForm.currency === cur ? 1 : Number.isFinite(parsedFx) && parsedFx > 0 ? parsedFx : ratesMap[expForm.currency] ?? 1;
  const parsedAmt = parseFloat(expForm.amount) || 0;
  const parsedExpTax = parseFloat(expForm.taxRate);
  const effectiveExpTaxRate = resolveEffectiveTaxRate(
    Number.isFinite(parsedExpTax) ? parsedExpTax : defaultPurchaseTaxRate,
    expForm.taxTreatment,
  );
  const autoVatInputH =
    effectiveExpTaxRate > 0
      ? Math.round((toHalalas(parsedAmt) * effectiveExpTaxRate) / (100 + effectiveExpTaxRate))
      : 0;
  const previewVatInput =
    expForm.vatInput.trim() !== ''
      ? Math.max(0, parseFloat(expForm.vatInput) || 0)
      : fromHalalas(autoVatInputH);
  const equivBaseAmt = fromHalalas(
    expForm.currency === cur ? toHalalas(parsedAmt) : mulFxHalalas(toHalalas(parsedAmt), activeFxRate),
  );

  const canDelete = state.currentRole !== 'accountant';

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-3">
        <div className="relative flex-1 min-w-[200px]">
          <Search className="w-4 h-4 text-slate-400 absolute top-1/2 -translate-y-1/2 start-3.5" />
          <input
            type="text"
            value={expSearch}
            onChange={(e) => setExpSearch(e.target.value)}
            placeholder={isAr ? 'بحث برقم المصروف، البيان، المستفيد، أو مركز التكلفة...' : 'Search expense#, title, beneficiary, or cost center...'}
            className="w-full ps-10 pe-4 py-2.5 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-sm outline-none focus:border-[#0A3D2C]"
          />
        </div>
        <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-xl px-4 py-2 text-xs font-bold flex items-center gap-2">
          <span className="text-slate-500">{t.totalExpensesLabel}:</span>
          <span className="font-mono text-red-600 font-extrabold tabular-nums">
            {formatCurrency(totalShown, cur, { isAr })}
          </span>
        </div>
        <button
          type="button"
          onClick={() => {
            const csv = ['Number,Date,Type,Title,Beneficiary,Category,CostCenter,Currency,Amount,BaseAmount,InputVAT,Status']
              .concat(
                visibleExpenses.map(
                  (e) =>
                    `${e.expenseNumber ?? e.id},${e.date.slice(0, 10)},${e.expenseType ?? 'other'},"${e.title.replace(/"/g, '""')}","${(e.beneficiary ?? '').replace(/"/g, '""')}","${e.category.replace(/"/g, '""')}","${(e.costCenter ?? '').replace(/"/g, '""')}",${e.currency ?? cur},${e.amount},${getExpenseBaseAmount(e)},${e.vatInput ?? 0},${e.status ?? 'paid'}`,
                ),
              )
              .join('\n');
            downloadTextFile('ostora_expenses.csv', csv);
          }}
          className="flex items-center gap-1.5 px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-[#1F332B] bg-white dark:bg-[#121E19] text-xs font-bold cursor-pointer"
        >
          <Download className="w-4 h-4" />
          <span>{t.exportCsv}</span>
        </button>
        <div className="flex items-center p-1 bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-xl">
          <button
            type="button"
            onClick={() => setViewMode('table')}
            title={isAr ? 'عرض جدول' : 'Table view'}
            className={`p-1.5 rounded-lg cursor-pointer ${viewMode === 'table' ? 'bg-[#0A3D2C] text-white' : 'text-slate-500'}`}
          >
            <List className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={() => setViewMode('cards')}
            title={isAr ? 'عرض بطاقات' : 'Cards view'}
            className={`p-1.5 rounded-lg cursor-pointer ${viewMode === 'cards' ? 'bg-[#0A3D2C] text-white' : 'text-slate-500'}`}
          >
            <LayoutGrid className="w-4 h-4" />
          </button>
        </div>
        <button
          onClick={() => {
            setFormError('');
            setExpForm({
              expenseNumber: nextExpenseNumber,
              date: new Date().toISOString().slice(0, 10),
              expenseType: 'other',
              title: '',
              category: isAr ? 'تشغيل' : 'Operations',
              beneficiary: '',
              branchId: state.settings.defaultBranchId ?? state.branches[0]?.id ?? '',
              costCenter: 'CC-MAIN',
              amount: '',
              taxRate: String(defaultPurchaseTaxRate),
              taxTreatment: 'standard',
              vatInput: '',
              currency: cur,
              exchangeRate: '1',
              paymentMethod: 'cash',
              paidFromBankId: state.banks[0]?.id ?? 'cash',
              status: 'paid',
              attachmentBase64: '',
              notes: '',
              isRecurringMonthly: false,
              reminderDate: '',
            });
            setExpModal({ open: true });
          }}
          className="flex items-center gap-1.5 px-4 py-2.5 rounded-xl bg-[#0A3D2C] text-white font-bold text-sm cursor-pointer whitespace-nowrap shrink-0"
        >
          <Plus className="w-4 h-4 text-[#C9A227]" />
          <span>{t.addExpense}</span>
        </button>
      </div>

      {/* KPI Summary Strip */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] p-4">
          <span className="text-[11px] font-bold text-slate-500 block">{isAr ? 'إجمالي المصروفات' : 'Total Expenses'}</span>
          <span className="text-lg font-extrabold font-mono tabular-nums text-rose-600 mt-1 block">
            {formatCurrency(expKpis.total, cur, { isAr })}
          </span>
        </div>
        <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] p-4">
          <span className="text-[11px] font-bold text-slate-500 block">{isAr ? 'المدفوعة فعلياً' : 'Paid Expenses'}</span>
          <span className="text-lg font-extrabold font-mono tabular-nums text-[#0A3D2C] dark:text-[#C9A227] mt-1 block">
            {formatCurrency(expKpis.paid, cur, { isAr })}
          </span>
        </div>
        <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] p-4">
          <span className="text-[11px] font-bold text-slate-500 block">{isAr ? 'ضريبة المدخلات' : 'Input VAT'}</span>
          <span className="text-lg font-extrabold font-mono tabular-nums text-emerald-700 dark:text-emerald-400 mt-1 block">
            {formatCurrency(expKpis.vatInput, cur, { isAr })}
          </span>
        </div>
        <div className="bg-white dark:bg-[#121E19] border border-[#C9A227]/35 rounded-[20px] p-4">
          <span className="text-[11px] font-bold text-slate-500 block">{isAr ? 'مصروفات متكررة شهرياً' : 'Monthly Recurring'}</span>
          <span className="text-lg font-extrabold font-mono tabular-nums mt-1 block">{expKpis.recurringCount}</span>
        </div>
      </div>

      {/* Filters Row */}
      <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] p-3 flex flex-wrap items-center gap-2">
        <select
          value={branchFilter}
          onChange={(e) => setBranchFilter(e.target.value)}
          className="px-3 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
        >
          <option value="all">{isAr ? 'كل الفروع' : 'All Branches'}</option>
          {state.branches.map((b) => (
            <option key={b.id} value={b.id}>{isAr ? b.nameAr : b.nameEn}</option>
          ))}
        </select>
        <select
          value={typeFilter}
          onChange={(e) => setTypeFilter(e.target.value as 'all' | ExpenseType)}
          className="px-3 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
        >
          <option value="all">{isAr ? 'كل الأنواع' : 'All Types'}</option>
          <option value="rent">{expenseTypeLabel('rent')}</option>
          <option value="electricity">{expenseTypeLabel('electricity')}</option>
          <option value="salaries">{expenseTypeLabel('salaries')}</option>
          <option value="maintenance">{expenseTypeLabel('maintenance')}</option>
          <option value="marketing">{expenseTypeLabel('marketing')}</option>
          <option value="other">{expenseTypeLabel('other')}</option>
        </select>

        <select
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value as 'all' | ExpenseStatus)}
          className="px-3 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
        >
          <option value="all">{isAr ? 'كل الحالات' : 'All Statuses'}</option>
          <option value="draft">{isAr ? 'مسودة' : 'Draft'}</option>
          <option value="approved">{isAr ? 'معتمد' : 'Approved'}</option>
          <option value="paid">{isAr ? 'مدفوع' : 'Paid'}</option>
          <option value="cancelled">{t.cancelled}</option>
        </select>

        {categories.length > 0 && (
          <div className="flex flex-wrap items-center gap-1.5">
            <button
              onClick={() => setCatFilter('all')}
              className={`px-2.5 py-1 rounded-lg text-xs font-bold cursor-pointer ${
                catFilter === 'all' ? 'bg-[#0A3D2C] text-white' : 'bg-slate-100 dark:bg-[#0A120F] text-slate-600 dark:text-slate-300'
              }`}
            >
              {t.all}
            </button>
            {categories.map((cat) => (
              <button
                key={cat}
                onClick={() => setCatFilter(cat)}
                className={`px-2.5 py-1 rounded-lg text-xs font-bold cursor-pointer ${
                  catFilter === cat ? 'bg-[#0A3D2C] text-white' : 'bg-slate-100 dark:bg-[#0A120F] text-slate-600 dark:text-slate-300'
                }`}
              >
                {cat}
              </button>
            ))}
          </div>
        )}
      </div>

      <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] overflow-hidden">
        {visibleExpenses.length === 0 ? (
          <div className="p-10 text-center space-y-3">
            <p className="text-sm font-bold text-slate-500">{t.noData}</p>
            {(expSearch || catFilter !== 'all' || branchFilter !== 'all' || typeFilter !== 'all' || statusFilter !== 'all') && (
              <button
                type="button"
                onClick={() => {
                  setExpSearch('');
                  setCatFilter('all');
                  setBranchFilter('all');
                  setTypeFilter('all');
                  setStatusFilter('all');
                }}
                className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#0A3D2C]/10 dark:bg-[#C9A227]/15 text-[#0A3D2C] dark:text-[#C9A227] text-xs font-extrabold cursor-pointer"
              >
                <RotateCcw className="w-3.5 h-3.5" />
                <span>{isAr ? 'إعادة ضبط الفلاتر' : 'Reset Filters'}</span>
              </button>
            )}
          </div>
        ) : viewMode === 'table' ? (
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead>
                <tr className="bg-slate-50 dark:bg-[#0A120F] border-b border-slate-200 dark:border-[#1F332B] text-slate-500">
                  <th className="text-start py-3 px-4 font-bold">{isAr ? 'المرجع والتاريخ' : 'Ref / Date'}</th>
                  <th className="text-start py-3 px-3 font-bold">{isAr ? 'البيان والمستفيد' : 'Title & Beneficiary'}</th>
                  <th className="text-start py-3 px-3 font-bold">{isAr ? 'التصنيف والنوع' : 'Category & Type'}</th>
                  <th className="text-start py-3 px-3 font-bold">{isAr ? 'الحساب / الفرع' : 'Account / Branch'}</th>
                  <th className="text-start py-3 px-3 font-bold">{t.status}</th>
                  <th className="text-end py-3 px-3 font-bold">{t.amount}</th>
                  <th className="text-end py-3 px-4 font-bold">{t.actions}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-[#1F332B]">
                {visibleExpenses.map((e) => {
                  const st = statusBadge(e.status);
                  const expCur = e.currency ?? cur;
                  const brName = state.branches.find((b) => b.id === e.branchId)?.[isAr ? 'nameAr' : 'nameEn'];
                  return (
                    <tr key={e.id} className="hover:bg-slate-50/70 dark:hover:bg-[#0A120F]/50 transition-colors">
                      <td className="py-3 px-4 font-mono whitespace-nowrap">
                        <span className="font-bold text-[#C9A227] block">{e.expenseNumber ?? e.id}</span>
                        <span className="text-[11px] text-slate-500">{e.date.slice(0, 10)}</span>
                      </td>
                      <td className="py-3 px-3 max-w-[240px]">
                        <div className="flex items-center gap-1.5">
                          <span className="font-bold text-slate-900 dark:text-slate-100 truncate">{e.title}</span>
                          {e.isRecurringMonthly && <Repeat className="w-3 h-3 text-[#C9A227] shrink-0" />}
                          {e.attachmentBase64 && <FileImage className="w-3 h-3 text-emerald-600 shrink-0" />}
                        </div>
                        <span className="text-[11px] text-slate-500 truncate block">
                          {e.beneficiary || '—'}{e.costCenter ? ` · ${e.costCenter}` : ''}
                        </span>
                      </td>
                      <td className="py-3 px-3 whitespace-nowrap">
                        <span className="font-bold block">{e.category}</span>
                        <span className="text-[11px] text-slate-500">{expenseTypeLabel(e.expenseType)}</span>
                      </td>
                      <td className="py-3 px-3 whitespace-nowrap">
                        <span className="font-medium block">{bankLabel(e.paidFromBankId)}</span>
                        <span className="text-[11px] text-slate-500">{brName ?? '—'}</span>
                      </td>
                      <td className="py-3 px-3 whitespace-nowrap">
                        <span className={`px-2 py-0.5 rounded-md text-[10px] font-bold ${st.cls}`}>{st.label}</span>
                        {(e.vatInput ?? 0) > 0 && (
                          <span className="block text-[10px] font-mono text-teal-700 dark:text-teal-300 mt-0.5 tabular-nums">
                            {isAr ? 'ض:' : 'VAT:'} {formatCurrency(e.vatInput ?? 0, expCur, { isAr })}
                          </span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-end whitespace-nowrap font-mono tabular-nums">
                        <span className="font-extrabold text-red-600 block">{formatCurrency(e.amount, expCur, { isAr })}</span>
                        {expCur !== cur && (
                          <span className="text-[10px] text-slate-400 block">≈ {formatCurrency(getExpenseBaseAmount(e), cur, { isAr })}</span>
                        )}
                      </td>
                      <td className="py-3 px-4 text-end whitespace-nowrap">
                        <div className="inline-flex items-center gap-1">
                          <button
                            onClick={() => {
                              setFormError('');
                              setExpForm({
                                expenseNumber: e.expenseNumber ?? e.id,
                                date: e.date.slice(0, 10),
                                expenseType: e.expenseType ?? 'other',
                                title: e.title,
                                category: e.category,
                                beneficiary: e.beneficiary ?? '',
                                branchId: e.branchId ?? state.settings.defaultBranchId ?? state.branches[0]?.id ?? '',
                                costCenter: e.costCenter ?? 'CC-MAIN',
                                amount: String(e.amount),
                                taxRate: String(e.taxRate ?? defaultPurchaseTaxRate),
                                taxTreatment: e.taxTreatment ?? 'standard',
                                vatInput: e.vatInput !== undefined ? String(e.vatInput) : '',
                                currency: expCur,
                                exchangeRate: String(e.exchangeRate ?? (expCur === cur ? 1 : ratesMap[expCur] ?? 1)),
                                paymentMethod: e.paymentMethod ?? 'cash',
                                paidFromBankId: e.paidFromBankId || state.banks[0]?.id || 'cash',
                                status: e.status ?? 'paid',
                                attachmentBase64: e.attachmentBase64 ?? '',
                                notes: e.notes ?? '',
                                isRecurringMonthly: Boolean(e.isRecurringMonthly),
                                reminderDate: e.reminderDate ?? '',
                              });
                              setExpModal({ open: true, editId: e.id });
                            }}
                            aria-label={t.edit}
                            className="p-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-[#1A2C24] cursor-pointer"
                          >
                            <Edit2 className="w-3.5 h-3.5 text-slate-500" />
                          </button>
                          {canDelete && (
                            <button
                              onClick={() => actions.deleteExpense(e.id)}
                              aria-label={t.delete}
                              className="p-1.5 rounded-lg hover:bg-red-50 dark:hover:bg-red-950/30 cursor-pointer"
                            >
                              <Trash2 className="w-3.5 h-3.5 text-red-600" />
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="divide-y divide-slate-100 dark:divide-[#1F332B]">
            {visibleExpenses.map((e) => {
              const st = statusBadge(e.status);
              const expCur = e.currency ?? cur;
              const brName = state.branches.find((b) => b.id === e.branchId)?.[isAr ? 'nameAr' : 'nameEn'];
              return (
                <div key={e.id} className="p-4 flex flex-wrap items-center justify-between gap-3">
                  <div className="min-w-0 space-y-0.5">
                    <div className="flex items-center gap-1.5 flex-wrap">
                      <span className="text-[10px] font-mono font-bold text-[#C9A227]">{e.expenseNumber ?? e.id}</span>
                      <span className={`px-2 py-0.5 rounded-md text-[10px] font-bold ${st.cls}`}>{st.label}</span>
                      <span className="px-2 py-0.5 rounded-md text-[10px] font-bold bg-slate-100 dark:bg-[#0A120F] text-slate-600 dark:text-slate-300">
                        {expenseTypeLabel(e.expenseType)}
                      </span>
                      {e.isRecurringMonthly && (
                        <span className="text-[10px] text-[#0A3D2C] dark:text-[#C9A227] font-bold flex items-center gap-0.5">
                          <Repeat className="w-3 h-3" /> {isAr ? 'شهري' : 'Monthly'}
                        </span>
                      )}
                      {e.reminderDate && (
                        <span className="text-[10px] text-amber-600 font-mono flex items-center gap-0.5">
                          <Bell className="w-3 h-3" /> {e.reminderDate}
                        </span>
                      )}
                      {e.attachmentBase64 && (
                        <span className="text-[10px] text-emerald-600 font-bold flex items-center gap-0.5">
                          <FileImage className="w-3 h-3" /> {isAr ? 'مرفق' : 'Receipt'}
                        </span>
                      )}
                      {(e.vatInput ?? 0) > 0 && (
                        <span className="px-1.5 py-0.5 rounded bg-teal-500/10 text-teal-700 dark:text-teal-300 text-[10px] font-mono font-bold">
                          {isAr ? 'ضريبة مدخلات:' : 'Input VAT:'} {formatCurrency(e.vatInput ?? 0, expCur, { isAr })}
                        </span>
                      )}
                    </div>
                    <h4 className="font-bold text-sm truncate">{e.title}</h4>
                    <p className="text-xs text-slate-500">
                      {e.category}
                      {e.beneficiary ? ` · ${e.beneficiary}` : ''}
                      {` · ${bankLabel(e.paidFromBankId)}`}
                      {brName ? ` · ${brName}` : ''}
                      {e.costCenter ? ` · ${e.costCenter}` : ''}
                      {` · ${new Date(e.date).toLocaleDateString()}`}
                    </p>
                  </div>
                  <div className="flex items-center gap-2.5 shrink-0">
                    <div className="text-end">
                      <span className="font-mono font-extrabold text-sm text-red-600 tabular-nums block">
                        {formatCurrency(e.amount, expCur, { isAr })}
                      </span>
                      {expCur !== cur && (
                        <span className="text-[10px] font-mono text-slate-400 tabular-nums block">
                          ≈ {formatCurrency(getExpenseBaseAmount(e), cur, { isAr })}
                        </span>
                      )}
                    </div>
                    <button
                      onClick={() => {
                        setFormError('');
                        setExpForm({
                          expenseNumber: e.expenseNumber ?? e.id,
                          date: e.date.slice(0, 10),
                          expenseType: e.expenseType ?? 'other',
                          title: e.title,
                          category: e.category,
                          beneficiary: e.beneficiary ?? '',
                          branchId: e.branchId ?? state.settings.defaultBranchId ?? state.branches[0]?.id ?? '',
                          costCenter: e.costCenter ?? 'CC-MAIN',
                          amount: String(e.amount),
                          taxRate: String(e.taxRate ?? defaultPurchaseTaxRate),
                          taxTreatment: e.taxTreatment ?? 'standard',
                          vatInput: e.vatInput !== undefined ? String(e.vatInput) : '',
                          currency: expCur,
                          exchangeRate: String(e.exchangeRate ?? (expCur === cur ? 1 : ratesMap[expCur] ?? 1)),
                          paymentMethod: e.paymentMethod ?? 'cash',
                          paidFromBankId: e.paidFromBankId || state.banks[0]?.id || 'cash',
                          status: e.status ?? 'paid',
                          attachmentBase64: e.attachmentBase64 ?? '',
                          notes: e.notes ?? '',
                          isRecurringMonthly: Boolean(e.isRecurringMonthly),
                          reminderDate: e.reminderDate ?? '',
                        });
                        setExpModal({ open: true, editId: e.id });
                      }}
                      aria-label={t.edit}
                      className="p-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-[#1A2C24] cursor-pointer"
                    >
                      <Edit2 className="w-4 h-4 text-slate-500" />
                    </button>
                    {canDelete && (
                      <button
                        onClick={() => actions.deleteExpense(e.id)}
                        aria-label={t.delete}
                        className="p-1.5 rounded-lg hover:bg-red-50 cursor-pointer"
                      >
                        <Trash2 className="w-4 h-4 text-red-600" />
                      </button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {expModal.open && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4 overflow-y-auto">
          <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] max-w-2xl w-full p-6 space-y-3 my-auto max-h-[92vh] overflow-y-auto">
            <div className="flex items-center justify-between">
              <h3 className="text-lg font-extrabold">{expModal.editId ? t.edit : t.addExpense}</h3>
              <button
                type="button"
                onClick={() => setExpModal({ open: false })}
                className="p-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-[#1A2C24] cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            {formError && (
              <div className="p-2.5 rounded-xl bg-red-50 dark:bg-red-950/30 border border-red-200 dark:border-red-900 text-xs font-bold text-red-700 dark:text-red-300">
                {formError}
              </div>
            )}

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'رقم المصروف' : 'Expense#'}</label>
                <input
                  value={expForm.expenseNumber}
                  onChange={(e) => setExpForm({ ...expForm, expenseNumber: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.date} *</label>
                <input
                  type="date"
                  value={expForm.date}
                  onChange={(e) => setExpForm({ ...expForm, date: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'نوع المصروف' : 'Expense Type'}</label>
                <select
                  value={expForm.expenseType}
                  onChange={(e) => {
                    const nextType = e.target.value as ExpenseType;
                    setExpForm({
                      ...expForm,
                      expenseType: nextType,
                      category: expenseTypeLabel(nextType),
                    });
                  }}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
                >
                  <option value="rent">{expenseTypeLabel('rent')}</option>
                  <option value="electricity">{expenseTypeLabel('electricity')}</option>
                  <option value="salaries">{expenseTypeLabel('salaries')}</option>
                  <option value="maintenance">{expenseTypeLabel('maintenance')}</option>
                  <option value="marketing">{expenseTypeLabel('marketing')}</option>
                  <option value="other">{expenseTypeLabel('other')}</option>
                </select>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.reason} *</label>
                <input
                  value={expForm.title}
                  maxLength={160}
                  onChange={(e) => {
                    setFormError('');
                    setExpForm({ ...expForm, title: e.target.value });
                  }}
                  placeholder={isAr ? 'بيان المصروف' : 'Expense description'}
                  className="w-full px-3.5 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'المستفيد' : 'Beneficiary'}</label>
                <input
                  value={expForm.beneficiary}
                  maxLength={160}
                  onChange={(e) => setExpForm({ ...expForm, beneficiary: e.target.value })}
                  placeholder={isAr ? 'اسم الجهة أو المورد المستفيد' : 'Beneficiary name'}
                  className="w-full px-3.5 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.category}</label>
                <input
                  value={expForm.category}
                  maxLength={80}
                  onChange={(e) => setExpForm({ ...expForm, category: e.target.value })}
                  placeholder={t.category}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.branch}</label>
                <select
                  value={expForm.branchId}
                  onChange={(e) => setExpForm({ ...expForm, branchId: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
                >
                  {state.branches.map((b) => (
                    <option key={b.id} value={b.id}>{isAr ? b.nameAr : b.nameEn}</option>
                  ))}
                </select>
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'مركز التكلفة' : 'Cost Center'}</label>
                <input
                  value={expForm.costCenter}
                  maxLength={120}
                  onChange={(e) => setExpForm({ ...expForm, costCenter: e.target.value })}
                  placeholder="CC-MAIN"
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
            </div>

            {/* Amount, Multi-Currency & Live Rate */}
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5 p-3 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B]">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.amount} *</label>
                <input
                  type="number"
                  min={0.01}
                  step="0.01"
                  value={expForm.amount}
                  onChange={(e) => {
                    setFormError('');
                    setExpForm({ ...expForm, amount: e.target.value });
                  }}
                  placeholder="0.00"
                  className="w-full px-3 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-mono tabular-nums"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'العملة' : 'Currency'}</label>
                <select
                  value={expForm.currency}
                  onChange={(e) => {
                    const nextC = e.target.value as CurrencyCode;
                    const fx = nextC === cur ? 1 : ratesMap[nextC] ?? 1;
                    setExpForm({ ...expForm, currency: nextC, exchangeRate: String(fx) });
                  }}
                  className="w-full px-2.5 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
                >
                  {Array.from(new Set<CurrencyCode>([...enabledCurrencies, expForm.currency])).map((code) => {
                    const meta = getCurrencyMeta(code);
                    return (
                      <option key={code} value={code}>{code} — {isAr ? meta.nameAr : meta.nameEn}</option>
                    );
                  })}
                </select>
              </div>
              <div>
                <div className="flex items-center justify-between mb-0.5">
                  <label className="text-[10px] font-bold text-slate-500">{t.exchangeRate}</label>
                  {expForm.currency !== cur && (
                    <button
                      type="button"
                      disabled={refreshingFx}
                      onClick={async () => {
                        setRefreshingFx(true);
                        try {
                          const res = await actions.refreshLiveExchangeRates(cur);
                          const live = res.rates[expForm.currency];
                          if (live) setExpForm((f) => ({ ...f, exchangeRate: String(live) }));
                        } finally {
                          setRefreshingFx(false);
                        }
                      }}
                      className="text-[10px] font-bold text-[#0A3D2C] dark:text-[#C9A227] cursor-pointer"
                    >
                      <RefreshCw className={`w-3 h-3 ${refreshingFx ? 'animate-spin' : ''}`} />
                    </button>
                  )}
                </div>
                <input
                  type="number"
                  min={0.0001}
                  step={0.0001}
                  disabled={expForm.currency === cur}
                  value={expForm.exchangeRate}
                  onChange={(e) => setExpForm({ ...expForm, exchangeRate: e.target.value })}
                  className="w-full px-2.5 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-mono disabled:opacity-60"
                />
              </div>
              <div className="flex flex-col justify-center">
                <span className="text-[10px] font-bold text-slate-500">{isAr ? 'المعادل بالأساسية' : 'Base Equiv.'}</span>
                <span className="text-xs font-extrabold font-mono text-[#0A3D2C] dark:text-[#C9A227] tabular-nums">
                  {formatCurrency(equivBaseAmt, cur, { isAr })}
                </span>
              </div>
            </div>

            {/* VAT Input Deduction & Tax Treatment */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5 p-3 rounded-xl bg-teal-500/5 border border-teal-500/20">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'المعاملة الضريبية' : 'Tax Treatment'}</label>
                <select
                  value={expForm.taxTreatment}
                  onChange={(e) => setExpForm({ ...expForm, taxTreatment: e.target.value as TaxTreatment })}
                  className="w-full px-2.5 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
                >
                  <option value="standard">{isAr ? 'خاضع للضريبة الأساسية' : 'Standard Rated'}</option>
                  <option value="zero">{isAr ? 'نسبة صفرية (0%)' : 'Zero Rated (0%)'}</option>
                  <option value="exempt">{isAr ? 'معفى من الضريبة' : 'Tax Exempt'}</option>
                </select>
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.vat} %</label>
                <input
                  type="number"
                  min={0}
                  max={100}
                  step="0.5"
                  value={expForm.taxRate}
                  onChange={(e) => setExpForm({ ...expForm, taxRate: e.target.value })}
                  className="w-full px-2.5 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">
                  {isAr ? `ضريبة المدخلات (تلقائي: ${previewVatInput.toFixed(2)})` : `Input VAT (Auto: ${previewVatInput.toFixed(2)})`}
                </label>
                <input
                  type="number"
                  min={0}
                  step="0.01"
                  value={expForm.vatInput}
                  onChange={(e) => setExpForm({ ...expForm, vatInput: e.target.value })}
                  placeholder={previewVatInput.toFixed(2)}
                  className="w-full px-2.5 py-2 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.paymentMethodLabel}</label>
                <select
                  value={expForm.paymentMethod}
                  onChange={(e) => setExpForm({ ...expForm, paymentMethod: e.target.value as PaymentMethodType })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
                >
                  <option value="cash">{t.payCash}</option>
                  <option value="pos_card">{t.payCard}</option>
                  <option value="transfer">{t.payTransfer}</option>
                </select>
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.paidFromAccount}</label>
                <select
                  value={expForm.paidFromBankId}
                  onChange={(e) => setExpForm({ ...expForm, paidFromBankId: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
                >
                  {state.banks.map((b) => (
                    <option key={b.id} value={b.id}>
                      {isAr ? b.nameAr : b.nameEn} ({formatCurrency(b.balance, b.currency ?? cur, { isAr })})
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.status}</label>
                <select
                  value={expForm.status}
                  onChange={(e) => setExpForm({ ...expForm, status: e.target.value as ExpenseStatus })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-bold"
                >
                  <option value="draft">{isAr ? 'مسودة' : 'Draft'}</option>
                  <option value="approved">{isAr ? 'معتمد' : 'Approved'}</option>
                  <option value="paid">{isAr ? 'مدفوع' : 'Paid'}</option>
                  <option value="cancelled">{t.cancelled}</option>
                </select>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5 items-center">
              <label className="flex items-center gap-2 text-xs font-bold cursor-pointer px-3 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B]">
                <input
                  type="checkbox"
                  checked={expForm.isRecurringMonthly}
                  onChange={(e) => setExpForm({ ...expForm, isRecurringMonthly: e.target.checked })}
                />
                <span>{isAr ? 'تكرار المصروف شهرياً' : 'Recurring Monthly'}</span>
              </label>
              <div>
                <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{isAr ? 'تاريخ التنبيه' : 'Reminder Date'}</label>
                <input
                  type="date"
                  value={expForm.reminderDate}
                  onChange={(e) => setExpForm({ ...expForm, reminderDate: e.target.value })}
                  className="w-full px-3 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs font-mono"
                />
              </div>
              <label className="flex items-center justify-center gap-1.5 px-3 py-2 rounded-xl border border-dashed border-slate-300 dark:border-[#1F332B] text-xs font-bold cursor-pointer hover:bg-slate-50 dark:hover:bg-[#0A120F]">
                <Upload className="w-3.5 h-3.5 text-[#0A3D2C] dark:text-[#C9A227]" />
                <span>{expForm.attachmentBase64 ? (isAr ? 'تم إرفاق الفاتورة ✓' : 'Receipt Attached ✓') : (isAr ? 'مرفق فاتورة المصروف' : 'Attach Receipt')}</span>
                <input
                  type="file"
                  accept="image/*"
                  className="hidden"
                  onChange={async (e) => {
                    const file = e.target.files?.[0];
                    if (!file) return;
                    const compressed = await compressImageToBase64(file);
                    setExpForm((prev) => ({ ...prev, attachmentBase64: compressed }));
                  }}
                />
              </label>
            </div>

            {expForm.attachmentBase64 && (
              <div className="flex items-center gap-2">
                <img src={expForm.attachmentBase64} alt="Receipt" className="h-14 rounded-lg border border-slate-200 dark:border-[#1F332B]" />
                <button
                  type="button"
                  onClick={() => setExpForm({ ...expForm, attachmentBase64: '' })}
                  className="text-xs text-red-600 font-bold cursor-pointer"
                >
                  {isAr ? 'إزالة المرفق' : 'Remove'}
                </button>
              </div>
            )}

            <div>
              <label className="text-[10px] font-bold text-slate-500 block mb-0.5">{t.notes}</label>
              <textarea
                rows={2}
                maxLength={500}
                value={expForm.notes}
                onChange={(e) => setExpForm({ ...expForm, notes: e.target.value })}
                placeholder={t.notes}
                className="w-full px-3.5 py-2 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] text-xs"
              />
            </div>

            <div className="flex gap-2 pt-2">
              <button
                onClick={() => setExpModal({ open: false })}
                className="flex-1 py-2.5 rounded-xl border border-slate-200 dark:border-[#1F332B] text-sm font-bold cursor-pointer"
              >
                {t.cancel}
              </button>
              <button
                onClick={() => {
                  const amt = parseFloat(expForm.amount) || 0;
                  if (!expForm.title.trim()) {
                    setFormError(isAr ? 'بيان المصروف إلزامي *' : 'Expense title is required *');
                    return;
                  }
                  if (amt <= 0) {
                    setFormError(isAr ? 'المبلغ إلزامي ويجب أن يكون أكبر من صفر *' : 'Amount must be > 0 *');
                    return;
                  }
                  actions.saveExpense(
                    {
                      expenseNumber: expForm.expenseNumber.trim() || nextExpenseNumber,
                      title: expForm.title.trim(),
                      category: expForm.category.trim() || expenseTypeLabel(expForm.expenseType),
                      expenseType: expForm.expenseType,
                      beneficiary: expForm.beneficiary.trim() || undefined,
                      branchId: expForm.branchId || undefined,
                      costCenter: expForm.costCenter.trim() || undefined,
                      amount: amt,
                      taxRate: effectiveExpTaxRate,
                      taxTreatment: expForm.taxTreatment,
                      vatInput: expForm.vatInput.trim() !== '' ? (parseFloat(expForm.vatInput) || 0) : undefined,
                      currency: expForm.currency,
                      exchangeRate: activeFxRate,
                      baseAmount: equivBaseAmt,
                      paymentMethod: expForm.paymentMethod,
                      paidFromBankId: expForm.paidFromBankId || 'cash',
                      status: expForm.status,
                      date: expForm.date ? new Date(expForm.date).toISOString() : new Date().toISOString(),
                      attachmentBase64: expForm.attachmentBase64 || undefined,
                      notes: expForm.notes.trim() || undefined,
                      isRecurringMonthly: expForm.isRecurringMonthly,
                      reminderDate: expForm.reminderDate || undefined,
                    },
                    expModal.editId,
                  );
                  setExpModal({ open: false });
                  actions.notify(
                    expForm.status === 'draft'
                      ? isAr
                        ? 'تم حفظ المصروف كمسودة دون خصم الرصيد'
                        : 'Expense saved as draft'
                      : isAr
                      ? 'تم حفظ المصروف وترحيل القيد المحاسبي وتحديث الرصيد'
                      : 'Expense saved, journal posted & account updated',
                  );
                }}
                className="flex-1 py-2.5 rounded-xl bg-[#0A3D2C] text-white text-sm font-bold cursor-pointer"
              >
                {t.save}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
