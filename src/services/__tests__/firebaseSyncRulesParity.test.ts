import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  sanitizeEntityForWrite,
  sanitizeWorkspaceFields,
  SUBCOLLECTIONS,
} from '../firebaseSync';
import { createDemoState, hydrateState } from '../../store/useErpStore';
import { PersistedState } from '../../types/erp';

const RULES_PATH = path.resolve(process.cwd(), 'firestore.rules');
const rulesText = fs.readFileSync(RULES_PATH, 'utf8');

const ID_RE = /^[a-zA-Z0-9_\-]+$/;
const CURRENCIES = ['SAR', 'YER', 'EGP', 'AED', 'USD', 'EUR', 'GBP', 'KWD', 'QAR', 'BHD', 'OMR', 'JOD', 'TRY', 'IQD', 'JPY'];
const ROLES = ['owner', 'accountant', 'cashier', 'salesman', 'warehouse'];

function extractValidatorKeys(fnName: string): { hasAll: string[]; hasOnly: string[] } {
  const fnRegex = new RegExp(`function\\s+${fnName}\\s*\\([^)]*\\)\\s*\\{([\\s\\S]*?)\\n\\s{4}\\}`, 'm');
  const match = rulesText.match(fnRegex);
  if (!match) {
    throw new Error(`Could not locate ${fnName} in firestore.rules`);
  }
  const body = match[1];
  const hasAllMatch = body.match(/data\.keys\(\)\.hasAll\(\[([\s\S]*?)\]\)/);
  const hasOnlyMatch = body.match(/data\.keys\(\)\.hasOnly\(\[([\s\S]*?)\]\)/);
  const parseList = (raw?: string) =>
    raw
      ? Array.from(raw.matchAll(/'([^']+)'/g)).map((m) => m[1])
      : [];
  return {
    hasAll: parseList(hasAllMatch?.[1]),
    hasOnly: parseList(hasOnlyMatch?.[1]),
  };
}

function assertWorkspaceValid(payload: Record<string, unknown>, uid: string) {
  const { hasAll, hasOnly } = extractValidatorKeys('isValidWorkspace');
  const keys = Object.keys(payload);
  for (const reqKey of hasAll) {
    expect(keys, `missing required Workspace key "${reqKey}"`).toContain(reqKey);
  }
  for (const key of keys) {
    expect(hasOnly, `unexpected Workspace key "${key}" rejected by hasOnly`).toContain(key);
  }
  expect(typeof payload.ownerId).toBe('string');
  expect(String(payload.ownerId)).toMatch(ID_RE);
  expect(payload.ownerId).toBe(uid);
  expect(typeof payload.companyName).toBe('string');
  expect((payload.companyName as string).length).toBeGreaterThanOrEqual(1);
  expect((payload.companyName as string).length).toBeLessThanOrEqual(160);
  expect(typeof payload.taxNumber).toBe('string');
  expect((payload.taxNumber as string).length).toBeLessThanOrEqual(64);
  expect(typeof payload.crNumber).toBe('string');
  expect((payload.crNumber as string).length).toBeLessThanOrEqual(64);
  expect(typeof payload.phone).toBe('string');
  expect((payload.phone as string).length).toBeLessThanOrEqual(40);
  expect(typeof payload.email).toBe('string');
  expect((payload.email as string).length).toBeLessThanOrEqual(160);
  expect(typeof payload.address).toBe('string');
  expect((payload.address as string).length).toBeLessThanOrEqual(300);
  expect(CURRENCIES).toContain(payload.currency);
  if ('enabledCurrencies' in payload) {
    const arr = payload.enabledCurrencies as unknown[];
    expect(Array.isArray(arr)).toBe(true);
    expect(arr.length).toBeGreaterThanOrEqual(1);
    expect(arr.length).toBeLessThanOrEqual(20);
    expect(CURRENCIES).toContain(arr[0]);
  }
  if ('exchangeRates' in payload) {
    const rates = payload.exchangeRates as Record<string, unknown>;
    expect(typeof rates).toBe('object');
    expect(Object.keys(rates).length).toBeLessThanOrEqual(20);
  }
  expect(typeof payload.isArabic).toBe('boolean');
  expect(typeof payload.isDarkMode).toBe('boolean');
  expect(typeof payload.autoBackupDaily).toBe('boolean');
  expect(typeof payload.monthlySalesGoal).toBe('number');
  expect(payload.monthlySalesGoal as number).toBeGreaterThanOrEqual(0);
  expect(typeof payload.defaultSalesTaxRate).toBe('number');
  expect(payload.defaultSalesTaxRate as number).toBeGreaterThanOrEqual(0);
  expect(payload.defaultSalesTaxRate as number).toBeLessThanOrEqual(100);
  expect(typeof payload.defaultPurchaseTaxRate).toBe('number');
  expect(payload.defaultPurchaseTaxRate as number).toBeGreaterThanOrEqual(0);
  expect(payload.defaultPurchaseTaxRate as number).toBeLessThanOrEqual(100);
  if ('autoCloudSync' in payload) expect(typeof payload.autoCloudSync).toBe('boolean');
  if ('autoSyncIntervalMinutes' in payload) {
    expect(typeof payload.autoSyncIntervalMinutes).toBe('number');
    expect(payload.autoSyncIntervalMinutes as number).toBeGreaterThanOrEqual(0);
    expect(payload.autoSyncIntervalMinutes as number).toBeLessThanOrEqual(1440);
  }
  if ('fxAutoIntervalHours' in payload) {
    expect(typeof payload.fxAutoIntervalHours).toBe('number');
    expect(payload.fxAutoIntervalHours as number).toBeGreaterThanOrEqual(1);
    expect(payload.fxAutoIntervalHours as number).toBeLessThanOrEqual(168);
  }
  if ('subscriptionMeta' in payload) {
    const sm = payload.subscriptionMeta as Record<string, unknown>;
    expect(Object.keys(sm).sort()).toEqual(
      ['autoRenew', 'billingCycle', 'endDate', 'paymentMethod', 'planId', 'startDate', 'status'],
    );
    expect(['free', 'basic', 'pro', 'enterprise']).toContain(sm.planId);
    expect(['monthly', 'yearly']).toContain(sm.billingCycle);
    expect(['active', 'expired', 'cancelled']).toContain(sm.status);
    expect(typeof sm.autoRenew).toBe('boolean');
  }
  expect(ROLES).toContain(payload.currentRole);
  const matrix = payload.permissionsMatrix as Record<string, unknown[]>;
  expect(Object.keys(matrix).sort()).toEqual(['accountant', 'cashier', 'owner', 'salesman', 'warehouse']);
  for (const role of Object.keys(matrix)) {
    expect(Array.isArray(matrix[role])).toBe(true);
    expect(matrix[role].length).toBeLessThanOrEqual(40);
    if (matrix[role].length > 0) {
      expect(typeof matrix[role][0]).toBe('string');
      expect((matrix[role][0] as string).length).toBeGreaterThanOrEqual(1);
      expect((matrix[role][0] as string).length).toBeLessThanOrEqual(40);
    }
  }
}

const SUBCOLLECTION_VALIDATOR_MAP = {
  invoices: 'isValidInvoice',
  recurringInvoices: 'isValidRecurringInvoice',
  returns: 'isValidReturnRecord',
  quotations: 'isValidQuotation',
  customers: 'isValidCustomer',
  suppliers: 'isValidSupplier',
  purchaseOrders: 'isValidPurchaseOrder',
  vouchers: 'isValidVoucher',
  journals: 'isValidJournalEntry',
  documents: 'isValidArchivedDocument',
  products: 'isValidProduct',
  employees: 'isValidEmployee',
  expenses: 'isValidExpense',
  banks: 'isValidBankAccount',
  branches: 'isValidBranch',
  warehouses: 'isValidWarehouse',
  chartOfAccounts: 'isValidChartAccount',
  stockMovements: 'isValidStockMovement',
  stocktakes: 'isValidStocktake',
  fixedAssets: 'isValidFixedAsset',
  loans: 'isValidLoanRecord',
  auditLogs: 'isValidAuditLogEntry',
  supportTickets: 'isValidSupportTicket',
} as const;

describe('Firestore Security Rules & Payload Parity', () => {
  const uid = 'TaBJYuYrYNWj1L3jkdGJZOQmhV22';
  const demo = createDemoState();

  it('produces a valid workspace create payload matching isValidWorkspace', () => {
    const payload: Record<string, unknown> = {
      ...sanitizeWorkspaceFields(uid, demo),
      createdAt: 'REQUEST_TIME',
      updatedAt: 'REQUEST_TIME',
    };
    assertWorkspaceValid(payload, uid);
  });

  it('sanitizes dirty legacy localStorage state into a valid workspace payload', () => {
    const dirtyRaw = {
      activePlan: '',
      trialStartIso: '',
      currentRole: 'superadmin' as unknown as PersistedState['currentRole'],
      permissionsMatrix: {
        owner: null,
        accountant: 'dashboard',
        salesman: [''],
      } as unknown as PersistedState['permissionsMatrix'],
      settings: {
        companyName: '   ',
        currency: 'XYZ' as unknown as PersistedState['settings']['currency'],
        enabledCurrencies: null as unknown as PersistedState['settings']['enabledCurrencies'],
        exchangeRates: { SAR: -5, BAD: 999 } as unknown as Record<string, number>,
        defaultSalesTaxRate: 250,
        defaultPurchaseTaxRate: -10,
        autoCloudSync: 'yes' as unknown as boolean,
        autoSyncIntervalMinutes: 99999,
        fxAutoIntervalHours: 0,
        logoBase64: 12345 as unknown as string,
      } as PersistedState['settings'],
    } as Partial<PersistedState>;

    const hydrated = hydrateState(dirtyRaw);
    const payload: Record<string, unknown> = {
      ...sanitizeWorkspaceFields(uid, hydrated),
      createdAt: 'REQUEST_TIME',
      updatedAt: 'REQUEST_TIME',
    };
    assertWorkspaceValid(payload, uid);
  });

  it('produces valid subcollection seed payloads matching firestore.rules validators', () => {
    for (const sub of SUBCOLLECTIONS) {
      const fnName = SUBCOLLECTION_VALIDATOR_MAP[sub];
      const { hasAll, hasOnly } = extractValidatorKeys(fnName);
      const items = (demo[sub] as unknown[]) ?? [];
      for (const item of items) {
        const payload: Record<string, unknown> = {
          ...sanitizeEntityForWrite(
            sub,
            uid,
            item,
            demo.settings.defaultSalesTaxRate,
            demo.settings.defaultPurchaseTaxRate,
            demo.settings.currency,
          ),
          createdAt: 'REQUEST_TIME',
          updatedAt: 'REQUEST_TIME',
        };
        const keys = Object.keys(payload);
        for (const reqKey of hasAll) {
          expect(keys, `${sub} missing required key "${reqKey}"`).toContain(reqKey);
        }
        for (const key of keys) {
          expect(hasOnly, `${sub} unexpected key "${key}" rejected by ${fnName}`).toContain(key);
        }
        expect(payload.ownerId).toBe(uid);
        expect(String(payload.id)).toMatch(ID_RE);
      }
    }
  });
});
