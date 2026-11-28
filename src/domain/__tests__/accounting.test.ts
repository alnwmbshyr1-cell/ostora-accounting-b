import { describe, expect, it } from 'vitest';
import {
  buildVoidReversalJournal,
  computeStatementsFromJournals,
  computeTrialBalanceFromJournals,
  computeUnifiedNetProfit,
  DEFAULT_CHART_OF_ACCOUNTS,
} from '../accounting';
import { computeFinancialRatios, computeReceivablesAging } from '../analytics';
import {
  calcLineNetHalalas,
  fromHalalas,
  getCurrencyMinorFactor,
  isBalancedJournalHalalas,
  mulFxHalalas,
  toHalalas,
} from '../halala';
import { DEFAULT_PERMISSIONS_MATRIX } from '../../constants/permissions';
import { PersistedState } from '../../types/erp';
import { numberToWordsTafqeet } from '../../utils/tafqeet';
import {
  buildZatcaTlvBase64,
  buildZatcaUblXml,
  decodeZatcaTlvBase64,
  validateZatcaPhase1,
} from '../../utils/zatca';

function makeTestState(): PersistedState {
  return {
    onboardingSeen: true,
    isLoggedIn: true,
    currentRole: 'owner',
    activePlan: 'enterprise',
    trialStartIso: '2026-01-01T00:00:00Z',
    settings: {
      companyName: 'Ostora Systems',
      taxNumber: '310482910400003',
      crNumber: '1010592831',
      phone: '0501234567',
      email: 'finance@ostora.systems',
      address: 'Riyadh',
      currency: 'SAR',
      displayCurrency: 'SAR',
      isArabic: true,
      isDarkMode: false,
      monthlySalesGoal: 120000,
      defaultSalesTaxRate: 15,
      defaultPurchaseTaxRate: 15,
      autoBackupDaily: true,
    },
    permissionsMatrix: DEFAULT_PERMISSIONS_MATRIX,
    invoices: [],
    recurringInvoices: [],
    returns: [],
    quotations: [],
    customers: [],
    suppliers: [],
    purchaseOrders: [],
    vouchers: [],
    journals: [],
    documents: [],
    products: [],
    employees: [],
    expenses: [],
    banks: [],
    branches: [],
    warehouses: [],
    chartOfAccounts: DEFAULT_CHART_OF_ACCOUNTS,
    stockMovements: [],
    stocktakes: [],
    auditLogs: [],
  };
}

describe('Currency-Aware Halala Integer Arithmetic', () => {
  it('detects 0, 2, and 3 decimal minor unit factors accurately', () => {
    expect(getCurrencyMinorFactor('SAR')).toBe(100);
    expect(getCurrencyMinorFactor('USD')).toBe(100);
    expect(getCurrencyMinorFactor('KWD')).toBe(1000);
    expect(getCurrencyMinorFactor('BHD')).toBe(1000);
    expect(getCurrencyMinorFactor('OMR')).toBe(1000);
    expect(getCurrencyMinorFactor('JPY')).toBe(1);
  });

  it('eliminates 0.1 + 0.2 floating-point drift in minor units', () => {
    const a = toHalalas(0.1, 'SAR');
    const b = toHalalas(0.2, 'SAR');
    expect(a + b).toBe(30);
    expect(fromHalalas(a + b, 'SAR')).toBe(0.3);

    const kwdMinor = toHalalas(12.345, 'KWD');
    expect(kwdMinor).toBe(12345);
    expect(fromHalalas(kwdMinor, 'KWD')).toBe(12.345);

    const jpyMinor = toHalalas(1500, 'JPY');
    expect(jpyMinor).toBe(1500);
    expect(fromHalalas(jpyMinor, 'JPY')).toBe(1500);
  });

  it('converts across currencies with different decimal places cleanly', () => {
    const sarHalalas = mulFxHalalas(toHalalas(10, 'KWD'), 12.22, 'KWD', 'SAR');
    expect(fromHalalas(sarHalalas, 'SAR')).toBe(122.2);

    const jpyToSarH = mulFxHalalas(toHalalas(1000, 'JPY'), 0.025, 'JPY', 'SAR');
    expect(fromHalalas(jpyToSarH, 'SAR')).toBe(25);
  });

  it('computes line net, discount, and 15% VAT in integer Halalas', () => {
    const res = calcLineNetHalalas(2, 100, 10, 15, 'SAR');
    expect(res.grossH).toBe(20000);
    expect(res.discountH).toBe(2000);
    expect(res.netH).toBe(18000);
    expect(res.taxH).toBe(2700);
    expect(res.totalH).toBe(20700);
  });
});

describe('Unified Net Profit & Double-Entry Statements', () => {
  it('computes net profit consistently as Revenue (Excl. VAT) - COGS - Operating Expenses', () => {
    const state = makeTestState();
    state.products = [
      { id: 'P1', name: 'POS Terminal', sku: 'POS-1', barcode: '6281001000001', qty: 10, cost: 400, price: 1000 },
    ];
    state.invoices = [
      {
        id: 'INV-1',
        customerId: 'C1',
        customerName: 'Alpha Co',
        customerPhone: '0500000001',
        description: 'Sale',
        items: [{ productId: 'P1', productName: 'POS Terminal', qty: 2, unitPrice: 1000, total: 2000, costPrice: 400 }],
        subtotal: 2000,
        vat: 300,
        total: 2300,
        status: 'paid',
        date: '2026-05-01',
        invoiceType: 'sales',
      },
      {
        id: 'INV-DRAFT',
        customerId: 'C1',
        customerName: 'Draft Co',
        customerPhone: '0500000001',
        description: 'Ignored draft',
        subtotal: 5000,
        vat: 750,
        total: 5750,
        status: 'draft',
        date: '2026-05-02',
        invoiceType: 'sales',
      },
    ];
    state.expenses = [
      {
        id: 'EXP-1',
        title: 'Rent',
        category: 'Rent',
        amount: 575,
        vatInput: 75,
        paidFromBankId: 'cash',
        status: 'paid',
        date: '2026-05-03',
      },
    ];

    const summary = computeUnifiedNetProfit(state);
    expect(summary.revenueExVat).toBe(2000);
    expect(summary.cogs).toBe(800);
    expect(summary.operatingExpenses).toBe(500);
    expect(summary.netProfit).toBe(700);
  });

  it('builds balanced Trial Balance, Financial Statements, and detects unbalanced journals', () => {
    const state = makeTestState();
    state.journals = [
      {
        id: 'J-1',
        reference: 'OPEN',
        description: 'Owner capital injection',
        date: '2026-01-01',
        entryType: 'manual',
        status: 'approved',
        lines: [
          { account: '1010 - Cash & Banks', debit: 50000, credit: 0 },
          { account: '3010 - Owner Capital', debit: 0, credit: 50000 },
        ],
      },
      {
        id: 'J-2',
        reference: 'SALE-1',
        description: 'Cash sale',
        date: '2026-01-05',
        entryType: 'auto',
        status: 'approved',
        lines: [
          { account: '1010 - Cash & Banks', debit: 1150, credit: 0 },
          { account: '4010 - Sales Revenue', debit: 0, credit: 1000 },
          { account: '2020 - Output VAT Payable', debit: 0, credit: 150 },
        ],
      },
    ];

    const tb = computeTrialBalanceFromJournals(state.journals);
    expect(tb.isBalanced).toBe(true);
    expect(tb.totalDebit).toBe(51150);
    expect(tb.totalCredit).toBe(51150);

    const statements = computeStatementsFromJournals(state);
    expect(statements.unbalancedJournals).toHaveLength(0);
    expect(statements.assetsTotal).toBe(51150);
    expect(statements.liabilitiesTotal).toBe(150);
    expect(statements.equityTotal).toBe(50000);
    expect(statements.netIncome).toBe(1000);
    expect(statements.balanceSheetBalanced).toBe(true);
  });

  it('generates an exact balanced Void & Reversal journal', () => {
    const rev = buildVoidReversalJournal({
      reversalId: 'JRN-REV-1',
      reference: 'INV-100',
      description: 'Void INV-100',
      date: '2026-05-10',
      originalLines: [
        { account: '1010 - Cash & Banks', debit: 1150, credit: 0 },
        { account: '4010 - Sales Revenue', debit: 0, credit: 1000 },
        { account: '2020 - Output VAT Payable', debit: 0, credit: 150 },
      ],
    });
    expect(rev.reference).toBe('REV-INV-100');
    const bal = isBalancedJournalHalalas(rev.lines);
    expect(bal.balanced).toBe(true);
    expect(bal.totalDebitH).toBe(115000);
    expect(rev.lines[0].credit).toBe(1150);
    expect(rev.lines[1].debit).toBe(1000);
  });
});

describe('ZATCA Phase 1 & 2 Compliance and Tafqeet', () => {
  it('validates 15-digit Saudi VAT number and round-trips TLV QR tags', () => {
    expect(validateZatcaPhase1('Ostora Co', '310482910400003').isCompliant).toBe(true);
    expect(validateZatcaPhase1('Ostora Co', '12345').isCompliant).toBe(false);

    const tlv = buildZatcaTlvBase64(
      'Ostora Trading',
      '310482910400003',
      '2026-05-10T10:30:00Z',
      '1150.00',
      '150.00',
    );
    const decoded = decodeZatcaTlvBase64(tlv);
    expect(decoded).toHaveLength(5);
    expect(decoded.find((d) => d.tag === 1)?.value).toBe('Ostora Trading');
    expect(decoded.find((d) => d.tag === 2)?.value).toBe('310482910400003');
    expect(decoded.find((d) => d.tag === 4)?.value).toBe('1150.00');
    expect(decoded.find((d) => d.tag === 5)?.value).toBe('150.00');
  });

  it('builds valid ZATCA UBL 2.1 XML invoice payload', () => {
    const xml = buildZatcaUblXml({
      invoiceId: 'INV-900',
      uuid: '11111111-2222-4333-8444-555555555555',
      icv: 9,
      pih: 'BASE64PIH==',
      issueDateIso: '2026-05-10T12:00:00Z',
      currency: 'SAR',
      sellerName: 'Ostora & Sons',
      sellerVat: '310482910400003',
      customerName: 'Alpha Client',
      subtotal: 1000,
      vat: 150,
      total: 1150,
    });
    expect(xml).toContain('<cbc:ID>INV-900</cbc:ID>');
    expect(xml).toContain('Ostora &amp; Sons');
    expect(xml).toContain('<cbc:TaxInclusiveAmount currencyID="SAR">1150.00</cbc:TaxInclusiveAmount>');
  });

  it('converts amounts to Arabic and English Tafqeet words across decimal precisions', () => {
    const arText = numberToWordsTafqeet(1250.5, 'SAR', 'ar');
    expect(arText).toContain('ريال سعودي');
    expect(arText).toContain('هللة');

    const enKwd = numberToWordsTafqeet(10.25, 'KWD', 'en');
    expect(enKwd).toContain('Kuwaiti Dinars');
    expect(enKwd).toContain('Two Hundred Fifty Fils');

    const enJpy = numberToWordsTafqeet(1500, 'JPY', 'en');
    expect(enJpy).toContain('Japanese Yen Only');
  });
});

describe('Receivables Aging Analysis', () => {
  it('classifies open receivables accurately across aging buckets', () => {
    const state = makeTestState();
    state.invoices = [
      {
        id: 'INV-CUR',
        customerId: 'C1',
        customerName: 'Current Co',
        customerPhone: '0500',
        description: 'Current invoice',
        subtotal: 1000,
        vat: 150,
        total: 1150,
        remainingAmount: 1150,
        status: 'pending',
        date: '2026-05-01',
        dueDate: '2026-05-25',
        invoiceType: 'sales',
      },
      {
        id: 'INV-15',
        customerId: 'C2',
        customerName: '15d Co',
        customerPhone: '0501',
        description: '15 days overdue',
        subtotal: 2000,
        vat: 300,
        total: 2300,
        remainingAmount: 1300,
        paidAmount: 1000,
        status: 'partial',
        date: '2026-04-15',
        dueDate: '2026-05-05',
        invoiceType: 'sales',
      },
      {
        id: 'INV-45',
        customerId: 'C3',
        customerName: '45d Co',
        customerPhone: '0502',
        description: '45 days overdue',
        subtotal: 500,
        vat: 75,
        total: 575,
        remainingAmount: 575,
        status: 'overdue',
        date: '2026-03-20',
        dueDate: '2026-04-05',
        invoiceType: 'sales',
      },
      {
        id: 'INV-90',
        customerId: 'C4',
        customerName: '90d Co',
        customerPhone: '0503',
        description: '90 days overdue',
        subtotal: 400,
        vat: 60,
        total: 460,
        remainingAmount: 460,
        status: 'overdue',
        date: '2026-02-01',
        dueDate: '2026-02-15',
        invoiceType: 'sales',
      },
      {
        id: 'INV-PAID',
        customerId: 'C5',
        customerName: 'Paid Co',
        customerPhone: '0504',
        description: 'Already paid',
        subtotal: 900,
        vat: 135,
        total: 1035,
        status: 'paid',
        date: '2026-02-01',
        dueDate: '2026-02-15',
        invoiceType: 'sales',
      },
    ];

    const aging = computeReceivablesAging(state, '2026-05-20');
    expect(aging.totalCount).toBe(4);
    expect(aging.totalOutstanding).toBe(3485);
    expect(aging.buckets.find((b) => b.id === 'current')?.amount).toBe(1150);
    expect(aging.buckets.find((b) => b.id === '1_30')?.amount).toBe(1300);
    expect(aging.buckets.find((b) => b.id === '31_60')?.amount).toBe(575);
    expect(aging.buckets.find((b) => b.id === '61_plus')?.amount).toBe(460);
  });
});

describe('Financial Ratios & Working Capital', () => {
  it('computes margins, liquidity ratios, working capital, and collection rate accurately', () => {
    const state = makeTestState();
    state.banks = [{ id: 'cash', nameAr: 'الصندوق', nameEn: 'Cash', accountNumber: 'CASH', balance: 25000 }];
    state.customers = [{ id: 'C1', name: 'Client', phone: '050', email: '', debt: 5000 }];
    state.suppliers = [{ id: 'S1', name: 'Vendor', phone: '055', category: 'Wholesale', payable: 10000 }];
    state.products = [{ id: 'P1', name: 'Item', sku: 'S-1', barcode: '123', qty: 10, cost: 500, price: 1000 }];
    state.invoices = [
      {
        id: 'INV-1',
        customerId: 'C1',
        customerName: 'Client',
        customerPhone: '050',
        description: 'Sale',
        items: [{ productId: 'P1', productName: 'Item', qty: 10, unitPrice: 1000, total: 10000, costPrice: 500 }],
        subtotal: 10000,
        vat: 1500,
        total: 11500,
        paidAmount: 6500,
        remainingAmount: 5000,
        status: 'partial',
        date: '2026-05-10',
        invoiceType: 'sales',
      },
    ];
    state.expenses = [
      { id: 'E1', title: 'Rent', category: 'Rent', amount: 1000, paidFromBankId: 'cash', status: 'paid', date: '2026-05-10' },
    ];

    const ratios = computeFinancialRatios(state);
    // Revenue = 10000, COGS = 5000 -> Gross Profit = 5000 (50.0%)
    // Net Profit = 5000 - 1000 = 4000 (40.0%)
    expect(ratios.grossMarginPct).toBe(50);
    expect(ratios.netMarginPct).toBe(40);
    // Current Assets = 25000 + 5000 + 5000 = 35000
    // Current Liabilities = 10000 (AP) + 1500 (Net VAT) = 11500
    expect(ratios.currentAssets).toBe(35000);
    expect(ratios.currentLiabilities).toBe(11500);
    expect(ratios.workingCapital).toBe(23500);
    expect(ratios.currentRatio).toBe(3.04);
    expect(ratios.quickRatio).toBe(2.61);
    expect(ratios.collectionRatePct).toBe(56.5);
  });
});

describe('Batch Monthly Payroll Summary', () => {
  it('computes net payroll across active staff with integer Halala precision and excludes inactive staff', async () => {
    const { computePayrollBatchSummary } = await import('../accounting');
    const res = computePayrollBatchSummary([
      { id: 'E1', salary: 8500.1, allowances: 1200.2, deductions: 0.05, status: 'active' },
      { id: 'E2', salary: 5800, allowances: 700, deductions: 250, status: 'active' },
      { id: 'E3', salary: 4000, allowances: 500, deductions: 0, status: 'on_leave' },
      { id: 'E4', salary: 6000, allowances: 0, deductions: 0, status: 'terminated' },
    ]);
    expect(res.eligibleCount).toBe(2);
    expect(res.eligibleIds).toEqual(['E1', 'E2']);
    expect(res.allowancesTotal).toBe(1900.2);
    expect(res.deductionsTotal).toBe(250.05);
    expect(res.netTotal).toBe(15950.25);
  });
});



