import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  sanitizeEntityForWrite,
  sanitizeWorkspaceFields,
  SUBCOLLECTIONS,
} from '../firebaseSync';
import { createDemoState } from '../../store/useErpStore';

const RULES_PATH = path.resolve(process.cwd(), 'firestore.rules');
const rulesText = fs.readFileSync(RULES_PATH, 'utf8');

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
    const { hasAll, hasOnly } = extractValidatorKeys('isValidWorkspace');
    const payload: Record<string, unknown> = {
      ...sanitizeWorkspaceFields(uid, demo),
      createdAt: 'REQUEST_TIME',
      updatedAt: 'REQUEST_TIME',
    };
    const keys = Object.keys(payload);
    for (const reqKey of hasAll) {
      expect(keys, `missing required Workspace key "${reqKey}"`).toContain(reqKey);
    }
    for (const key of keys) {
      expect(hasOnly, `unexpected Workspace key "${key}" rejected by hasOnly`).toContain(key);
    }
    expect(payload.ownerId).toBe(uid);
    expect(Object.keys(payload.exchangeRates as Record<string, number>).length).toBeLessThanOrEqual(20);
    expect((payload.enabledCurrencies as string[]).length).toBeGreaterThanOrEqual(1);
    expect((payload.enabledCurrencies as string[]).length).toBeLessThanOrEqual(20);
    const matrix = payload.permissionsMatrix as Record<string, string[]>;
    expect(Object.keys(matrix).sort()).toEqual(['accountant', 'cashier', 'owner', 'salesman', 'warehouse']);
    for (const role of Object.keys(matrix)) {
      expect(matrix[role].length).toBeLessThanOrEqual(40);
    }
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
        expect(String(payload.id)).toMatch(/^[a-zA-Z0-9_\-]+$/);
      }
    }
  });
});
