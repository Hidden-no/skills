import { ConflictError } from "./store.js";

export class PointsError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

export async function earn(store, { userId, amount, expiresAt }) {
  if (!Number.isInteger(amount) || amount <= 0) throw new PointsError("invalid", "ポイントは1以上の整数にする");

  for (;;) {
    const { data, ver } = await store.get(userId);
    const account = data ?? { lots: [], spent: {} };
    account.lots.push({ amount, expiresAt });

    try {
      await store.put(userId, account, { ifVer: ver });
      return;
    } catch (error) {
      if (!(error instanceof ConflictError)) throw error;
    }
  }
}

const total = (lots) => lots.reduce((sum, lot) => sum + lot.amount, 0);

export async function spend(store, { userId, amount, requestId, now }) {
  if (!Number.isInteger(amount) || amount <= 0) throw new PointsError("invalid", "ポイントは1以上の整数にする");

  for (;;) {
    const { data, ver } = await store.get(userId);
    const account = data ?? { lots: [], spent: {} };
    if (Object.hasOwn(account.spent, requestId)) return { balance: account.spent[requestId].balance };

    const usable = account.lots.filter((lot) => now < lot.expiresAt).sort((a, b) => a.expiresAt - b.expiresAt);
    if (total(usable) < amount) throw new PointsError("short", "ポイントが足りない");

    let left = amount;

    for (const lot of usable) {
      const used = Math.min(lot.amount, left);
      lot.amount -= used;
      left -= used;
    }

    account.lots = account.lots.filter((lot) => lot.amount > 0);
    const balance = total(usable);
    account.spent = Object.fromEntries([...Object.entries(account.spent), [requestId, { amount, balance }]]);

    try {
      await store.put(userId, account, { ifVer: ver });
      return { balance };
    } catch (error) {
      if (!(error instanceof ConflictError)) throw error;
    }
  }
}
