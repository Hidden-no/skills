import assert from "node:assert/strict";
import { test } from "node:test";
import { earn, PointsError } from "./points.js";
import { memoryStore } from "./store.js";

test("貯めたポイントが期限と一緒に残る", async () => {
  const store = memoryStore();
  await earn(store, { userId: "u1", amount: 100, expiresAt: 5000 });
  assert.deepEqual((await store.get("u1")).data.lots, [{ amount: 100, expiresAt: 5000 }]);
});

test("0ポイントは貯められない", async () => {
  await assert.rejects(earn(memoryStore(), { userId: "u1", amount: 0, expiresAt: 5000 }), PointsError);
});
