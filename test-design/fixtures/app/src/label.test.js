import assert from "node:assert/strict";
import { test } from "node:test";
import { balanceLabel } from "./label.js";

test("ポイントがあれば数を出す", () => {
  assert.equal(balanceLabel(120), "120ポイント");
});
