import React, { Suspense, useEffect, useMemo, useRef, useState } from 'react';
import {
  Badge,
  BarChart3,
  BookOpen,
  Building2,
  CheckCircle2,
  ClipboardList,
  Code2,
  CreditCard,
  Crown,
  FolderArchive,
  FolderTree,
  HelpCircle,
  Landmark,
  Languages,
  LayoutDashboard,
  Lock,
  LogOut,
  Menu,
  Moon,
  Package,
  PanelLeftClose,
  PanelLeftOpen,
  Printer,
  Receipt,
  Repeat,
  RotateCcw,
  ScanBarcode,
  Search,
  Settings,
  ShieldCheck,
  ShoppingBag,
  Sparkles,
  Sun,
  Truck,
  Users,
  Wallet,
  Wifi,
  X,
} from 'lucide-react';
import { LANGUAGE_OPTIONS, strings } from './data/translations';
import { BatchPrintItem, Invoice, LanguageCode, Quotation, ReturnRecord, RouteId, Voucher } from './types/erp';
import { useFirebase } from './contexts/FirebaseContext';
import { useErpStore } from './store/useErpStore';
import { AuthOnboardingFlow } from './components/AuthOnboardingFlow';
import { ROLE_LABELS } from './constants/permissions';
import { formatCurrency } from './utils/currencies';
import { ErpScreenRouter } from './screens';
import { BatchPrintModal } from './components/BatchPrintModal';
import { PrintPreviewModal } from './components/PrintPreviewModal';
import { OfflineIndicator, PWAInstallButton } from './components/PWAInstallButton';
import appIconImg from './assets/images/ostora_app_icon_1794578215972.jpg';

const FlutterStudioView = React.lazy(() =>
  import('./components/FlutterStudioView').then((m) => ({ default: m.FlutterStudioView })),
);

export default function App() {
  const { user, syncStatus, resendVerificationEmail } = useFirebase();
  const store = useErpStore();
  const { state, actions, allowedRoutes, hasPermission, toastMsg, pendingInvites, localeStrings } = store;
  const currentLang: LanguageCode = state.settings.language ?? (state.settings.isArabic ? 'ar' : 'en');
  const isAr = currentLang === 'ar' || currentLang === 'ur';
  const t = localeStrings;

  const [workspaceMode, setWorkspaceMode] = useState<'erp' | 'flutter'>('erp');
  const [route, setRoute] = useState<RouteId>('dashboard');
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);
  const [printInvoice, setPrintInvoice] = useState<Invoice | null>(null);
  const [printVoucher, setPrintVoucher] = useState<Voucher | null>(null);
  const [printReturn, setPrintReturn] = useState<ReturnRecord | null>(null);
  const [printQuotation, setPrintQuotation] = useState<Quotation | null>(null);
  const [batchPrintItems, setBatchPrintItems] = useState<BatchPrintItem[]>([]);
  const [smartQuery, setSmartQuery] = useState('');
  const [searchFocused, setSearchFocused] = useState(false);
  const [activeSearchIdx, setActiveSearchIdx] = useState(0);
  const smartSearchInputRef = useRef<HTMLInputElement>(null);
  const smartSearchBoxRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setWorkspaceMode('erp');
        smartSearchInputRef.current?.focus();
        setSearchFocused(true);
      } else if (e.key === 'Escape') {
        setSearchFocused(false);
        smartSearchInputRef.current?.blur();
      }
    };
    const onClickOutside = (e: MouseEvent) => {
      if (smartSearchBoxRef.current && !smartSearchBoxRef.current.contains(e.target as Node)) {
        setSearchFocused(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    document.addEventListener('mousedown', onClickOutside);
    return () => {
      window.removeEventListener('keydown', onKeyDown);
      document.removeEventListener('mousedown', onClickOutside);
    };
  }, []);

  const allNavItems: { id: RouteId; label: string; icon: React.ComponentType<{ className?: string }> }[] = [
    { id: 'dashboard', label: t.dashboard, icon: LayoutDashboard },
    { id: 'pos', label: t.pos, icon: ScanBarcode },
    { id: 'invoices', label: t.invoices, icon: Receipt },
    { id: 'recurring_invoices', label: t.recurring_invoices, icon: Repeat },
    { id: 'returns', label: t.returns, icon: RotateCcw },
    { id: 'quotations', label: t.quotations, icon: ClipboardList },
    { id: 'customers', label: t.customers, icon: Users },
    { id: 'suppliers', label: t.suppliers, icon: Truck },
    { id: 'purchase_orders', label: t.purchase_orders, icon: ShoppingBag },
    { id: 'vouchers', label: t.vouchers, icon: CreditCard },
    { id: 'chart_of_accounts', label: t.chart_of_accounts, icon: FolderTree },
    { id: 'journals', label: t.journals, icon: BookOpen },
    { id: 'documents', label: t.documents, icon: FolderArchive },
    { id: 'inventory', label: t.inventory, icon: Package },
    { id: 'warehouses', label: t.warehouses, icon: Building2 },
    { id: 'employees', label: t.employees, icon: Badge },
    { id: 'expenses', label: t.expenses, icon: Wallet },
    { id: 'banks', label: t.banks, icon: Landmark },
    { id: 'reports', label: t.reports, icon: BarChart3 },
    { id: 'ai_analytics', label: t.ai_analytics, icon: Sparkles },
    { id: 'audit_log', label: t.audit_log, icon: ShieldCheck },
    { id: 'subscription', label: t.subscription, icon: Crown },
    { id: 'settings', label: t.settings, icon: Settings },
    { id: 'help', label: t.help, icon: HelpCircle },
  ];

  interface SmartSearchItem {
    key: string;
    route: RouteId;
    category: string;
    title: string;
    subtitle: string;
    badge?: string;
    invoiceObj?: Invoice;
  }

  const smartSearchResults = useMemo<SmartSearchItem[]>(() => {
    if (!state.onboardingSeen || !state.isLoggedIn || !user) return [];
    const q = smartQuery.trim().toLowerCase();
    if (!q) return [];
    const results: SmartSearchItem[] = [];
    const cur = state.settings.currency;

    for (const nav of allNavItems) {
      if (!hasPermission(nav.id)) continue;
      const arLabel = strings.ar[nav.id].toLowerCase();
      const enLabel = strings.en[nav.id].toLowerCase();
      if (arLabel.includes(q) || enLabel.includes(q) || nav.id.includes(q)) {
        results.push({
          key: `nav-${nav.id}`,
          route: nav.id,
          category: t.screensGroup,
          title: nav.label,
          subtitle: isAr ? `الانتقال إلى ${nav.label}` : `Open ${nav.label}`,
        });
      }
    }

    if (hasPermission('invoices')) {
      for (const inv of state.invoices) {
        if (
          inv.id.toLowerCase().includes(q) ||
          inv.customerName.toLowerCase().includes(q) ||
          inv.description.toLowerCase().includes(q)
        ) {
          results.push({
            key: `inv-${inv.id}`,
            route: 'invoices',
            category: t.invoices,
            title: `${inv.id} · ${inv.customerName}`,
            subtitle: inv.description || t[inv.status],
            badge: formatCurrency(inv.total, inv.currency ?? cur, { isAr }),
            invoiceObj: inv,
          });
        }
      }
    }

    if (hasPermission('customers')) {
      for (const c of state.customers) {
        if (
          c.id.toLowerCase().includes(q) ||
          c.name.toLowerCase().includes(q) ||
          c.phone.toLowerCase().includes(q) ||
          c.email.toLowerCase().includes(q)
        ) {
          results.push({
            key: `cust-${c.id}`,
            route: 'customers',
            category: t.customers,
            title: c.name,
            subtitle: `${c.id} · ${c.phone || c.email || '—'}`,
            badge: formatCurrency(c.debt, c.currency ?? cur, { isAr }),
          });
        }
      }
    }

    if (hasPermission('suppliers')) {
      for (const s of state.suppliers) {
        if (
          s.id.toLowerCase().includes(q) ||
          s.name.toLowerCase().includes(q) ||
          s.phone.toLowerCase().includes(q) ||
          s.category.toLowerCase().includes(q)
        ) {
          results.push({
            key: `sup-${s.id}`,
            route: 'suppliers',
            category: t.suppliers,
            title: s.name,
            subtitle: `${s.id} · ${s.category || s.phone || '—'}`,
            badge: formatCurrency(s.payable, s.currency ?? cur, { isAr }),
          });
        }
      }
    }

    if (hasPermission('inventory')) {
      for (const p of state.products) {
        if (
          p.id.toLowerCase().includes(q) ||
          p.name.toLowerCase().includes(q) ||
          p.sku.toLowerCase().includes(q) ||
          p.barcode.toLowerCase().includes(q)
        ) {
          results.push({
            key: `prd-${p.id}`,
            route: 'inventory',
            category: t.inventory,
            title: p.name,
            subtitle: `${p.sku} · ${p.barcode}`,
            badge: `${p.qty} × ${formatCurrency(p.price, cur, { isAr })}`,
          });
        }
      }
    }

    if (hasPermission('quotations')) {
      for (const qt of state.quotations) {
        if (qt.id.toLowerCase().includes(q) || qt.customerName.toLowerCase().includes(q)) {
          results.push({
            key: `qt-${qt.id}`,
            route: 'quotations',
            category: t.quotations,
            title: `${qt.id} · ${qt.customerName}`,
            subtitle: `${t.validUntil}: ${qt.validUntil}`,
            badge: `${qt.total.toFixed(0)} ${cur}`,
          });
        }
      }
    }

    if (hasPermission('purchase_orders')) {
      for (const po of state.purchaseOrders) {
        if (
          po.id.toLowerCase().includes(q) ||
          po.supplierName.toLowerCase().includes(q) ||
          po.productName.toLowerCase().includes(q)
        ) {
          results.push({
            key: `po-${po.id}`,
            route: 'purchase_orders',
            category: t.purchase_orders,
            title: `${po.id} · ${po.supplierName}`,
            subtitle: po.productName,
            badge: `${po.total.toFixed(0)} ${cur}`,
          });
        }
      }
    }

    if (hasPermission('vouchers')) {
      for (const v of state.vouchers) {
        if (
          v.id.toLowerCase().includes(q) ||
          v.partyName.toLowerCase().includes(q) ||
          v.reason.toLowerCase().includes(q)
        ) {
          results.push({
            key: `vch-${v.id}`,
            route: 'vouchers',
            category: t.vouchers,
            title: `${v.id} · ${v.partyName}`,
            subtitle: v.reason,
            badge: `${v.amount.toFixed(0)} ${cur}`,
          });
        }
      }
    }

    if (hasPermission('expenses')) {
      for (const exp of state.expenses) {
        if (
          exp.id.toLowerCase().includes(q) ||
          exp.title.toLowerCase().includes(q) ||
          exp.category.toLowerCase().includes(q)
        ) {
          results.push({
            key: `exp-${exp.id}`,
            route: 'expenses',
            category: t.expenses,
            title: exp.title,
            subtitle: `${exp.id} · ${exp.category}`,
            badge: `${exp.amount.toFixed(0)} ${cur}`,
          });
        }
      }
    }

    if (hasPermission('recurring_invoices')) {
      for (const rec of state.recurringInvoices) {
        if (
          rec.id.toLowerCase().includes(q) ||
          rec.customerName.toLowerCase().includes(q) ||
          rec.description.toLowerCase().includes(q)
        ) {
          results.push({
            key: `rec-${rec.id}`,
            route: 'recurring_invoices',
            category: t.recurring_invoices,
            title: `${rec.id} · ${rec.customerName}`,
            subtitle: `${rec.nextRunDate} · ${rec.description}`,
            badge: `${(rec.subtotal * (1 + rec.taxRate / 100)).toFixed(0)} ${rec.currency}`,
          });
        }
      }
    }

    if (hasPermission('documents')) {
      for (const d of state.documents) {
        if (
          d.id.toLowerCase().includes(q) ||
          d.title.toLowerCase().includes(q) ||
          d.partyName.toLowerCase().includes(q) ||
          d.referenceId.toLowerCase().includes(q)
        ) {
          results.push({
            key: `doc-${d.id}`,
            route: 'documents',
            category: t.documents,
            title: `${d.id} · ${d.title}`,
            subtitle: `${d.partyName || '—'} · ${d.fileName || d.docType}`,
          });
        }
      }
    }

    return results.slice(0, 12);
  }, [
    smartQuery,
    state.onboardingSeen,
    state.isLoggedIn,
    user,
    state.invoices,
    state.recurringInvoices,
    state.documents,
    state.customers,
    state.suppliers,
    state.products,
    state.quotations,
    state.purchaseOrders,
    state.vouchers,
    state.expenses,
    state.settings.currency,
    state.permissionsMatrix,
    state.currentRole,
    currentLang,
    isAr,
  ]);

  if (!state.onboardingSeen || !state.isLoggedIn || !user) {
    return (
      <AuthOnboardingFlow
        isAr={isAr}
        language={currentLang}
        onboardingSeen={state.onboardingSeen}
        onToggleLanguage={actions.toggleLanguage}
        onSelectLanguage={actions.setLanguage}
        onFinishOnboarding={() => actions.setOnboardingSeen(true)}
        onLoginSuccess={() => {
          actions.setLoggedIn(true);
          const nextAllowed = state.permissionsMatrix[state.currentRole] ?? ['dashboard'];
          if (!nextAllowed.includes(route)) {
            setRoute(nextAllowed[0] ?? 'dashboard');
          }
        }}
        onRestoreBackupJson={actions.importBackupJson}
        onRestoreAutosave={actions.restoreFromAutosave}
      />
    );
  }


  const navItems = allNavItems.filter((item) => hasPermission(item.id));

  const navGroups: { id: string; label: string; routes: RouteId[] }[] = [
    {
      id: 'overview',
      label: isAr ? 'القيادة ونقطة البيع' : 'Overview & POS',
      routes: ['dashboard', 'pos', 'ai_analytics'],
    },
    {
      id: 'sales',
      label: isAr ? 'المبيعات والعملاء' : 'Sales & Receivables',
      routes: ['invoices', 'recurring_invoices', 'quotations', 'returns', 'customers'],
    },
    {
      id: 'purchasing',
      label: isAr ? 'المشتريات والمخزون' : 'Purchasing & Inventory',
      routes: ['suppliers', 'purchase_orders', 'inventory', 'warehouses'],
    },
    {
      id: 'finance',
      label: isAr ? 'المالية والمحاسبة' : 'Finance & Ledger',
      routes: ['vouchers', 'expenses', 'banks', 'chart_of_accounts', 'journals', 'reports'],
    },
    {
      id: 'admin',
      label: isAr ? 'الإدارة والنظام' : 'HR & Governance',
      routes: ['employees', 'documents', 'audit_log', 'subscription', 'settings', 'help'],
    },
  ];

  const todayKey = new Date().toISOString().slice(0, 10);
  const overdueNavCount = state.invoices.filter(
    (inv) =>
      inv.status !== 'cancelled' &&
      inv.status !== 'draft' &&
      inv.status !== 'paid' &&
      inv.invoiceType !== 'quotation' &&
      inv.invoiceType !== 'return' &&
      (inv.status === 'overdue' || Boolean(inv.dueDate && inv.dueDate < todayKey)),
  ).length;
  const lowStockNavCount = state.products.filter(
    (p) => p.status !== 'service' && p.qty <= (p.minStock ?? 10),
  ).length;
  const pendingPoNavCount = state.purchaseOrders.filter(
    (po) => po.status === 'draft' || po.status === 'approved' || po.status === 'ordered',
  ).length;

  const navCountBadge = (id: RouteId): { count: number; urgent?: boolean } | null => {
    if (id === 'invoices' && overdueNavCount > 0) return { count: overdueNavCount, urgent: true };
    if (id === 'inventory' && lowStockNavCount > 0) return { count: lowStockNavCount, urgent: true };
    if (id === 'purchase_orders' && pendingPoNavCount > 0) return { count: pendingPoNavCount };
    return null;
  };

  const candidateBottomTabs: { id: RouteId; label: string; icon: React.ComponentType<{ className?: string }> }[] = [
    { id: 'dashboard', label: t.dashboard, icon: LayoutDashboard },
    { id: 'invoices', label: t.invoices, icon: Receipt },
    { id: 'quotations', label: t.quotations, icon: ClipboardList },
    { id: 'inventory', label: t.inventory, icon: Package },
    { id: 'reports', label: t.reports, icon: BarChart3 },
  ];
  const visibleBottomTabs = candidateBottomTabs.filter((tab) => hasPermission(tab.id));
  const bottomTabs =
    visibleBottomTabs.length > 0
      ? visibleBottomTabs
      : navItems.slice(0, 5);

  const navigateTo = (r: RouteId) => {
    setWorkspaceMode('erp');
    setRoute(r);
    setDrawerOpen(false);
  };

  const roleText = isAr ? ROLE_LABELS[state.currentRole].ar : ROLE_LABELS[state.currentRole].en;
  const routeAllowed = hasPermission(route);


  const hasPrintModalOpen = Boolean(
    printInvoice || printVoucher || printReturn || printQuotation || batchPrintItems.length > 0,
  );

  return (
    <div className="min-h-dvh flex flex-col bg-[#F6F7F5] dark:bg-[#0A120F] text-slate-900 dark:text-slate-100">
      {/* Top App Bar (compact + iOS safe-area top) */}
      <header className="no-print sticky top-0 z-30 pt-safe bg-[#0A3D2C] text-white border-b border-white/10">
        <div className="h-14 px-4 flex items-center justify-between gap-2 sm:gap-4">
          <div className="flex items-center gap-2.5 min-w-0">
            {workspaceMode === 'erp' && (
              <button
                onClick={() => setDrawerOpen(true)}
                className="lg:hidden p-1.5 rounded-lg hover:bg-white/10 cursor-pointer"
                aria-label="Open Navigation Drawer"
              >
                <Menu className="w-5 h-5" />
              </button>
            )}
            <span className="font-extrabold text-sm sm:text-lg whitespace-nowrap shrink-0 truncate">
              {t.appName}
            </span>
          </div>

          {/* Workspace Mode Switch */}
          <nav className="flex items-center gap-1 bg-black/20 p-1 rounded-xl shrink-0">
            <button
              onClick={() => setWorkspaceMode('erp')}
              className={`px-2.5 sm:px-3 py-1 rounded-lg text-xs font-bold whitespace-nowrap transition-colors cursor-pointer ${
                workspaceMode === 'erp' ? 'bg-[#C9A227] text-slate-950' : 'text-white/80 hover:text-white'
              }`}
            >
              {t.erpWorkspace}
            </button>
            <button
              onClick={() => setWorkspaceMode('flutter')}
              className={`flex items-center gap-1.5 px-2.5 sm:px-3 py-1 rounded-lg text-xs font-bold whitespace-nowrap transition-colors cursor-pointer ${
                workspaceMode === 'flutter' ? 'bg-[#C9A227] text-slate-950' : 'text-white/80 hover:text-white'
              }`}
            >
              <Code2 className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">{t.flutterStudio}</span>
              <span className="sm:hidden">Flutter</span>
            </button>
          </nav>

          {/* PWA Install, 6-Language Switcher & Theme Toggle */}
          <div className="flex items-center gap-1.5 shrink-0">
            <PWAInstallButton isAr={isAr} />
            <div className="flex items-center gap-1 px-2 py-1 rounded-lg bg-white/10 hover:bg-white/15 text-xs font-bold">
              <Languages className="w-3.5 h-3.5 text-[#C9A227] shrink-0" />
              <select
                value={currentLang}
                onChange={(e) => actions.setLanguage(e.target.value as LanguageCode)}
                aria-label="Language"
                className="bg-transparent text-white text-xs font-bold outline-none cursor-pointer"
              >
                {LANGUAGE_OPTIONS.map((opt) => (
                  <option key={opt.code} value={opt.code} className="bg-[#0A3D2C] text-white">
                    {opt.nativeLabel}
                  </option>
                ))}
              </select>
            </div>
            <button
              onClick={actions.toggleDarkMode}
              className="p-2 rounded-lg hover:bg-white/10 cursor-pointer"
              aria-label={t.darkMode}
            >
              {state.settings.isDarkMode ? (
                <Sun className="w-4 h-4 text-[#C9A227]" />
              ) : (
                <Moon className="w-4 h-4 text-white" />
              )}
            </button>
          </div>
        </div>
      </header>

      {/* Main Workspace */}
      {workspaceMode === 'flutter' ? (
        <main className="flex-1 max-w-7xl w-full mx-auto p-4 sm:p-6">
          <Suspense
            fallback={
              <div className="bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-[20px] p-10 text-center text-sm text-slate-500">
                {isAr ? 'جاري تحميل استوديو Flutter...' : 'Loading Flutter Studio...'}
              </div>
            }
          >
            <FlutterStudioView isAr={isAr} />
          </Suspense>
        </main>
      ) : (
        <div className="flex-1 flex max-w-[1440px] w-full mx-auto">
          {/* Persistent Desktop Drawer */}
          <aside
            className={`no-print hidden lg:flex shrink-0 flex-col border-e border-slate-200 dark:border-[#1F332B] bg-white dark:bg-[#121E19] p-3 transition-[width] duration-150 ${
              sidebarCollapsed ? 'lg:w-[76px]' : 'lg:w-64'
            }`}
          >
            <div className={`p-2.5 mb-2 rounded-2xl bg-[#0A3D2C] text-white flex items-center ${sidebarCollapsed ? 'justify-center' : 'justify-between gap-2'}`}>
              <div className="flex items-center gap-2.5 min-w-0">
                <img
                  src={state.settings.logoBase64 || appIconImg}
                  alt="Ostora Logo"
                  referrerPolicy="no-referrer"
                  className="w-9 h-9 rounded-xl border border-[#C9A227] object-cover shrink-0"
                />
                {!sidebarCollapsed && (
                  <div className="min-w-0">
                    <p className="text-xs font-extrabold truncate">{state.settings.companyName}</p>
                    <p className="text-[11px] text-[#C9A227] font-mono truncate">
                      {roleText} · {state.settings.currency}
                      {state.settings.displayCurrency && state.settings.displayCurrency !== state.settings.currency
                        ? ` → ${state.settings.displayCurrency}`
                        : ''}
                    </p>
                  </div>
                )}
              </div>
              {!sidebarCollapsed && (
                <button
                  type="button"
                  onClick={() => setSidebarCollapsed(true)}
                  aria-label={isAr ? 'طي القائمة الجانبية' : 'Collapse sidebar'}
                  title={isAr ? 'طي القائمة' : 'Collapse'}
                  className="p-1.5 rounded-lg text-white/75 hover:text-white hover:bg-white/10 cursor-pointer shrink-0"
                >
                  <PanelLeftClose className="w-4 h-4" />
                </button>
              )}
            </div>

            {sidebarCollapsed && (
              <button
                type="button"
                onClick={() => setSidebarCollapsed(false)}
                aria-label={isAr ? 'توسيع القائمة الجانبية' : 'Expand sidebar'}
                title={isAr ? 'توسيع القائمة' : 'Expand'}
                className="mb-2 mx-auto p-2 rounded-xl border border-slate-200 dark:border-[#1F332B] text-slate-600 dark:text-slate-300 hover:border-[#C9A227] cursor-pointer"
              >
                <PanelLeftOpen className="w-4 h-4" />
              </button>
            )}

            <div className="flex-1 overflow-y-auto space-y-3 pe-0.5">
              {navGroups.map((group) => {
                const items = group.routes
                  .map((r) => navItems.find((n) => n.id === r))
                  .filter((x): x is (typeof navItems)[number] => Boolean(x));
                if (items.length === 0) return null;
                return (
                  <div key={group.id} className="space-y-0.5">
                    {!sidebarCollapsed && (
                      <p className="px-3 pt-1 pb-1 text-[11px] font-bold text-slate-400 dark:text-slate-500">
                        {group.label}
                      </p>
                    )}
                    {items.map((item) => {
                      const Icon = item.icon;
                      const active = route === item.id;
                      const badge = navCountBadge(item.id);
                      return (
                        <button
                          key={item.id}
                          onClick={() => navigateTo(item.id)}
                          aria-current={active ? 'page' : undefined}
                          title={item.label}
                          className={`w-full flex items-center ${
                            sidebarCollapsed ? 'justify-center px-2' : 'justify-between gap-2 px-3'
                          } py-2 rounded-xl text-xs font-bold transition-colors cursor-pointer ${
                            active
                              ? 'bg-[#0A3D2C] text-white'
                              : 'text-slate-700 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-[#1A2C24]'
                          }`}
                        >
                          <span className="flex items-center gap-2.5 min-w-0">
                            <Icon className={`w-4 h-4 shrink-0 ${active ? 'text-[#C9A227]' : ''}`} />
                            {!sidebarCollapsed && <span className="truncate">{item.label}</span>}
                          </span>
                          {!sidebarCollapsed && badge && (
                            <span
                              className={`text-[11px] font-mono font-extrabold tabular-nums shrink-0 ${
                                active
                                  ? 'text-[#C9A227]'
                                  : badge.urgent
                                  ? 'text-rose-600 dark:text-rose-400'
                                  : 'text-slate-400'
                              }`}
                            >
                              {badge.count}
                            </span>
                          )}
                        </button>
                      );
                    })}
                  </div>
                );
              })}
            </div>

            <div className="pt-2 mt-2 border-t border-slate-200 dark:border-[#1F332B] space-y-2">
              {!sidebarCollapsed && (
                <div className="px-2.5 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B]">
                  <p className="text-[10px] text-slate-400 font-semibold truncate">{user?.email}</p>
                  <p className="text-[11px] font-bold text-[#0A3D2C] dark:text-[#C9A227] truncate">{roleText}</p>
                </div>
              )}
              <button
                onClick={() => actions.logoutPreserveData()}
                title={t.logout}
                className={`w-full flex items-center ${
                  sidebarCollapsed ? 'justify-center px-2' : 'gap-2.5 px-3'
                } py-2.5 rounded-xl text-xs font-bold text-red-600 hover:bg-red-50 dark:hover:bg-red-950/20 cursor-pointer`}
              >
                <LogOut className="w-4 h-4 shrink-0" />
                {!sidebarCollapsed && <span>{t.logout}</span>}
              </button>
            </div>
          </aside>

          {/* Main Content Viewport */}
          <main className={`flex-1 min-w-0 p-4 sm:p-6 pb-24 lg:pb-8 ${hasPrintModalOpen ? 'no-print' : ''}`}>
            {/* Global Smart Search Bar */}
            <div ref={smartSearchBoxRef} className="no-print relative mb-4">
              <div className="relative flex items-center">
                <Search className="w-4 h-4 text-slate-400 absolute start-3.5 pointer-events-none" />
                <input
                  ref={smartSearchInputRef}
                  type="text"
                  value={smartQuery}
                  onFocus={() => setSearchFocused(true)}
                  onChange={(e) => {
                    setSmartQuery(e.target.value);
                    setActiveSearchIdx(0);
                    setSearchFocused(true);
                  }}
                  onKeyDown={(e) => {
                    if (smartSearchResults.length === 0) return;
                    if (e.key === 'ArrowDown') {
                      e.preventDefault();
                      setActiveSearchIdx((prev) => (prev + 1) % smartSearchResults.length);
                    } else if (e.key === 'ArrowUp') {
                      e.preventDefault();
                      setActiveSearchIdx((prev) => (prev - 1 + smartSearchResults.length) % smartSearchResults.length);
                    } else if (e.key === 'Enter') {
                      e.preventDefault();
                      const chosen = smartSearchResults[activeSearchIdx] ?? smartSearchResults[0];
                      if (chosen) {
                        navigateTo(chosen.route);
                        setSmartQuery('');
                        setSearchFocused(false);
                      }
                    }
                  }}
                  placeholder={t.smartSearchPlaceholder}
                  aria-label={t.smartSearchPlaceholder}
                  className="w-full ps-10 pe-16 py-2.5 rounded-xl bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] text-xs sm:text-sm outline-none focus:border-[#0A3D2C] dark:focus:border-[#C9A227] transition-colors"
                />
                {smartQuery ? (
                  <button
                    type="button"
                    onClick={() => {
                      setSmartQuery('');
                      setActiveSearchIdx(0);
                      smartSearchInputRef.current?.focus();
                    }}
                    aria-label={t.cancel}
                    className="absolute end-3 p-1 rounded-lg text-slate-400 hover:text-slate-700 dark:hover:text-white cursor-pointer"
                  >
                    <X className="w-4 h-4" />
                  </button>
                ) : (
                  <kbd className="hidden sm:inline-block absolute end-3 px-1.5 py-0.5 text-[10px] font-mono font-bold text-slate-400 border border-slate-200 dark:border-[#1F332B] rounded">
                    Ctrl+K
                  </kbd>
                )}
              </div>

              {searchFocused && smartQuery.trim().length === 0 && (
                <div className="absolute z-40 top-full inset-x-0 mt-1.5 bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-2xl shadow-xl p-3 space-y-2">
                  <p className="text-[11px] font-bold text-slate-400 px-1">
                    {isAr ? 'انتقال سريع إلى الشاشات الرئيسية' : 'Quick Jump to Primary Modules'}
                  </p>
                  <div className="flex flex-wrap gap-1.5">
                    {navItems.slice(0, 8).map((item) => {
                      const Icon = item.icon;
                      return (
                        <button
                          key={`qj-${item.id}`}
                          type="button"
                          onClick={() => {
                            navigateTo(item.id);
                            setSearchFocused(false);
                          }}
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-slate-50 dark:bg-[#0A120F] border border-slate-200 dark:border-[#1F332B] hover:border-[#0A3D2C] dark:hover:border-[#C9A227] text-xs font-bold cursor-pointer transition-colors whitespace-nowrap shrink-0"
                        >
                          <Icon className="w-3.5 h-3.5 text-[#0A3D2C] dark:text-[#C9A227]" />
                          <span>{item.label}</span>
                        </button>
                      );
                    })}
                  </div>
                </div>
              )}

              {searchFocused && smartQuery.trim().length > 0 && (
                <div className="absolute z-40 top-full inset-x-0 mt-1.5 bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] rounded-2xl shadow-xl overflow-hidden max-h-80 overflow-y-auto">
                  {smartSearchResults.length === 0 ? (
                    <p className="p-4 text-xs text-slate-500 text-center">{t.smartSearchNoResults}</p>
                  ) : (
                    <div className="divide-y divide-slate-100 dark:divide-[#1F332B]">
                      {smartSearchResults.map((res, idx) => (
                        <div
                          key={res.key}
                          onMouseEnter={() => setActiveSearchIdx(idx)}
                          onClick={() => {
                            navigateTo(res.route);
                            setSmartQuery('');
                            setSearchFocused(false);
                          }}
                          role="button"
                          tabIndex={0}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter' || e.key === ' ') {
                              e.preventDefault();
                              navigateTo(res.route);
                              setSmartQuery('');
                              setSearchFocused(false);
                            }
                          }}
                          className={`w-full px-4 py-2.5 flex items-center justify-between gap-3 text-start transition-colors cursor-pointer ${
                            idx === activeSearchIdx
                              ? 'bg-emerald-50/70 dark:bg-[#1A2C24]'
                              : 'hover:bg-slate-50 dark:hover:bg-[#1A2C24]'
                          }`}
                        >
                          <div className="min-w-0">
                            <p className="text-xs sm:text-sm font-bold truncate">{res.title}</p>
                            <p className="text-[11px] text-slate-500 truncate">
                              {res.category} · {res.subtitle}
                            </p>
                          </div>
                          <div className="flex items-center gap-2 shrink-0">
                            {res.badge && (
                              <span className="font-mono text-xs font-extrabold tabular-nums text-[#0A3D2C] dark:text-[#C9A227]">
                                {res.badge}
                              </span>
                            )}
                            {res.invoiceObj && (
                              <button
                                type="button"
                                aria-label={isAr ? `طباعة ${res.invoiceObj.id}` : `Print ${res.invoiceObj.id}`}
                                onClick={(e) => {
                                  e.stopPropagation();
                                  setPrintInvoice(res.invoiceObj!);
                                  setSmartQuery('');
                                  setSearchFocused(false);
                                }}
                                className="p-1.5 rounded-lg border border-slate-200 dark:border-[#1F332B] hover:border-[#C9A227] text-slate-500 hover:text-[#0A3D2C] dark:hover:text-[#C9A227] cursor-pointer"
                              >
                                <Printer className="w-3.5 h-3.5" />
                              </button>
                            )}
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Pending Workspace Team Invites & Email Verification Banner */}
            {user && !user.emailVerified && (
              <div className="no-print mb-3 px-4 py-2.5 rounded-2xl bg-amber-50 dark:bg-amber-950/30 border border-amber-300 dark:border-amber-800 flex items-center justify-between gap-3 text-xs">
                <span className="font-bold text-amber-800 dark:text-amber-300">
                  {isAr
                    ? 'يرجى توثيق بريدك الإلكتروني لتفعيل المزامنة السحابية الكاملة.'
                    : 'Please verify your email address to enable full cloud sync.'}
                </span>
                <button
                  type="button"
                  onClick={() => void resendVerificationEmail()}
                  className="px-3 py-1 rounded-lg bg-amber-600 text-white font-bold shrink-0 cursor-pointer"
                >
                  {isAr ? 'إعادة الإرسال' : 'Resend'}
                </button>
              </div>
            )}
            {pendingInvites.length > 0 && (
              <div className="no-print mb-3 space-y-2">
                {pendingInvites.map((inv) => (
                  <div
                    key={inv.id}
                    className="px-4 py-2.5 rounded-2xl bg-emerald-50 dark:bg-emerald-950/30 border border-emerald-300 dark:border-emerald-800 flex flex-wrap items-center justify-between gap-3 text-xs"
                  >
                    <span className="font-bold text-[#0A3D2C] dark:text-emerald-200">
                      {isAr
                        ? `دعوة فريق معلقة من "${inv.companyName}" بصلاحية (${ROLE_LABELS[inv.role].ar})`
                        : `Pending workspace invite from "${inv.companyName}" (${ROLE_LABELS[inv.role].en})`}
                    </span>
                    <button
                      type="button"
                      onClick={() => void actions.acceptPendingInvite(inv)}
                      className="px-3 py-1.5 rounded-lg bg-[#0A3D2C] text-white font-bold cursor-pointer"
                    >
                      {isAr ? 'قبول والانضمام' : 'Accept & Join'}
                    </button>
                  </div>
                ))}
              </div>
            )}

            <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
              <h1 className="text-xl font-extrabold truncate">{t[route]}</h1>
              <span className="text-xs text-slate-500 dark:text-slate-400 font-mono tabular-nums whitespace-nowrap shrink-0">
                {roleText}
                {state.settings.countryCode ? ` · ${state.settings.countryCode}` : ''} · {state.settings.currency} ·{' '}
                {user
                  ? syncStatus === 'syncing'
                    ? t.syncingCloud
                    : t.cloudConnected
                  : isAr
                  ? 'أوفلاين'
                  : 'Offline'}
              </span>
            </div>

            {!routeAllowed ? (
              <div className="rounded-[20px] bg-white dark:bg-[#121E19] border border-slate-200 dark:border-[#1F332B] p-10 text-center max-w-lg mx-auto mt-8 space-y-4">
                <div className="w-14 h-14 mx-auto rounded-2xl bg-red-500/10 text-red-600 flex items-center justify-center">
                  <Lock className="w-7 h-7" />
                </div>
                <h2 className="text-lg font-extrabold">{t.noPermission}</h2>
                <p className="text-xs text-slate-500">
                  {isAr
                    ? `دورك الحالي (${roleText}) لا يملك صلاحية عرض شاشة "${t[route]}".`
                    : `Your active role (${roleText}) does not have access to "${t[route]}".`}
                </p>
                <button
                  onClick={() => navigateTo(allowedRoutes[0] ?? 'dashboard')}
                  className="px-5 py-2.5 rounded-xl bg-[#0A3D2C] text-white text-xs font-bold cursor-pointer"
                >
                  {isAr ? 'العودة للصفحة المتاحة' : 'Go to Allowed Page'}
                </button>
              </div>
            ) : (
              <ErpScreenRouter
                route={route}
                store={store}
                onNavigate={navigateTo}
                onPrintInvoice={setPrintInvoice}
                onPrintVoucher={setPrintVoucher}
                onPrintReturn={setPrintReturn}
                onPrintQuotation={setPrintQuotation}
                onOpenBatchPrint={setBatchPrintItems}
              />
            )}
          </main>
        </div>
      )}

      {/* Mobile Slide-out Drawer */}
      {drawerOpen && (
        <div className="fixed inset-0 z-50 lg:hidden flex">
          <div className="fixed inset-0 bg-black/50 backdrop-blur-xs" onClick={() => setDrawerOpen(false)} />
          <div className="relative w-72 max-w-[82vw] bg-white dark:bg-[#121E19] h-full flex flex-col p-4 pt-safe pb-safe z-10 shadow-2xl">
            <div className="flex items-center justify-between pb-3 mb-3 border-b border-slate-200 dark:border-[#1F332B]">
              <div className="flex items-center gap-2.5 min-w-0">
                <img
                  src={state.settings.logoBase64 || appIconImg}
                  alt="Ostora"
                  referrerPolicy="no-referrer"
                  className="w-9 h-9 rounded-xl border border-[#C9A227] object-cover shrink-0"
                />
                <div className="min-w-0">
                  <span className="block font-extrabold text-sm truncate">{t.appName}</span>
                  <span className="block text-[11px] text-[#C9A227] font-mono">{roleText}</span>
                </div>
              </div>
              <button onClick={() => setDrawerOpen(false)} className="p-1.5 rounded-lg cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="flex-1 overflow-y-auto space-y-3">
              {navGroups.map((group) => {
                const items = group.routes
                  .map((r) => navItems.find((n) => n.id === r))
                  .filter((x): x is (typeof navItems)[number] => Boolean(x));
                if (items.length === 0) return null;
                return (
                  <div key={`m-${group.id}`} className="space-y-0.5">
                    <p className="px-3 pt-1 pb-1 text-[11px] font-bold text-slate-400 dark:text-slate-500">
                      {group.label}
                    </p>
                    {items.map((item) => {
                      const Icon = item.icon;
                      const active = route === item.id;
                      const badge = navCountBadge(item.id);
                      return (
                        <button
                          key={item.id}
                          onClick={() => navigateTo(item.id)}
                          className={`w-full flex items-center justify-between gap-3 px-3 py-2.5 rounded-xl text-xs font-bold cursor-pointer ${
                            active ? 'bg-[#0A3D2C] text-white' : 'text-slate-700 dark:text-slate-300'
                          }`}
                        >
                          <span className="flex items-center gap-3 min-w-0">
                            <Icon className={`w-4 h-4 shrink-0 ${active ? 'text-[#C9A227]' : ''}`} />
                            <span className="truncate">{item.label}</span>
                          </span>
                          {badge && (
                            <span
                              className={`text-[11px] font-mono font-extrabold tabular-nums ${
                                active ? 'text-[#C9A227]' : badge.urgent ? 'text-rose-600 dark:text-rose-400' : 'text-slate-400'
                              }`}
                            >
                              {badge.count}
                            </span>
                          )}
                        </button>
                      );
                    })}
                  </div>
                );
              })}
            </div>
            <button
              onClick={() => {
                setDrawerOpen(false);
                actions.logoutPreserveData();
              }}
              className="mt-2 flex items-center gap-2.5 px-3 py-2.5 rounded-xl text-xs font-bold text-red-600 hover:bg-red-50 dark:hover:bg-red-950/20 cursor-pointer"
            >
              <LogOut className="w-4 h-4" />
              <span>{t.logout}</span>
            </button>
          </div>
        </div>
      )}

      {/* Mobile Bottom Navigation (iOS safe-area bottom + dynamic permitted tabs) */}
      {workspaceMode === 'erp' && (
        <nav
          className={`no-print lg:hidden fixed bottom-0 inset-x-0 z-30 pb-safe bg-white/95 dark:bg-[#121E19]/95 backdrop-blur-md border-t border-slate-200 dark:border-[#1F332B] grid ${
            bottomTabs.length === 1
              ? 'grid-cols-1'
              : bottomTabs.length === 2
              ? 'grid-cols-2'
              : bottomTabs.length === 3
              ? 'grid-cols-3'
              : bottomTabs.length === 4
              ? 'grid-cols-4'
              : 'grid-cols-5'
          }`}
        >
          {bottomTabs.map((tab) => {
            const Icon = tab.icon;
            const active = route === tab.id;
            return (
              <button
                key={tab.id}
                onClick={() => navigateTo(tab.id)}
                className={`h-14 flex flex-col items-center justify-center gap-0.5 text-[10px] font-bold cursor-pointer ${
                  active ? 'text-[#0A3D2C] dark:text-[#C9A227]' : 'text-slate-500'
                }`}
              >
                <Icon className="w-5 h-5" />
                <span className="truncate max-w-[68px]">{tab.label}</span>
              </button>
            );
          })}
        </nav>
      )}

      {/* Global Toast Banner */}
      {toastMsg && (
        <div
          role="status"
          aria-live="polite"
          className="no-print fixed bottom-20 lg:bottom-6 end-4 z-50 flex items-center gap-2.5 px-4 py-3 rounded-xl bg-[#0A3D2C] text-white text-xs font-bold shadow-xl border border-[#C9A227]/70 max-w-sm"
        >
          {toastMsg.includes('Firestore') ? (
            <Wifi className="w-4 h-4 text-[#C9A227] shrink-0" />
          ) : (
            <CheckCircle2 className="w-4 h-4 text-[#C9A227] shrink-0" />
          )}
          <span className="leading-relaxed">{toastMsg}</span>
        </div>
      )}

      {/* Offline Status Banner */}
      <OfflineIndicator isAr={isAr} />

      {/* Printable A4 ZATCA Invoice, Credit Note, Quotation & Voucher Modal */}
      <PrintPreviewModal
        invoice={printInvoice}
        voucher={printVoucher}
        returnRecord={printReturn}
        quotation={printQuotation}
        company={state.settings}
        onClose={() => {
          setPrintInvoice(null);
          setPrintVoucher(null);
          setPrintReturn(null);
          setPrintQuotation(null);
        }}
      />

      {/* Batch Multi-Document Printer Modal */}
      <BatchPrintModal
        items={batchPrintItems}
        company={state.settings}
        onClose={() => setBatchPrintItems([])}
      />
    </div>
  );
}
