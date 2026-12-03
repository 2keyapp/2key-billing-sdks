import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { BillingApiClient } from "./api.js";

const config = { apiBaseUrl: "https://billing.example", publicKeyPem: "k", storagePrefix: "t" };

describe("server-side trial client", () => {
  it("sends product/plan only, with the bearer token, and unwraps data", async () => {
    const calls: { url: string; init: RequestInit }[] = [];
    const fake = (async (url: string, init: RequestInit) => {
      calls.push({ url, init });
      return new Response(JSON.stringify({ success: true, data: { id: "7", status: "active" } }), {
        status: 201,
      });
    }) as unknown as typeof fetch;
    const api = new BillingApiClient(config, fake);
    const grant = await api.startTrial({ accessToken: "tok", productCode: "IDR", planCode: "p" });
    assert.equal(grant.id, "7");
    assert.equal(calls[0].url, "https://billing.example/api/v1/trials");
    assert.deepEqual(JSON.parse(String(calls[0].init.body)), { productCode: "IDR", planCode: "p" });
    assert.equal((calls[0].init.headers as Record<string, string>).Authorization, "Bearer tok");
    await api.convertTrial({ accessToken: "tok", grantId: "7" });
    assert.equal(calls[1].url, "https://billing.example/api/v1/trials/7/conversion");
    assert.deepEqual(JSON.parse(String(calls[1].init.body)), {});
  });

  it("throws on a refusal", async () => {
    const fake = (async () =>
      new Response(JSON.stringify({ success: false, code: "TRIAL_ALREADY_USED" }), {
        status: 409,
      })) as unknown as typeof fetch;
    const api = new BillingApiClient(config, fake);
    await assert.rejects(api.startTrial({ accessToken: "tok", productCode: "IDR", planCode: "p" }));
  });
});
