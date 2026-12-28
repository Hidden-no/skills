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
