import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { BillingApiClient } from "./api.js";
import { parsePlan } from "./catalog.js";
import { portalHandoffUrl } from "../auth/auth.js";

describe("parsePlan", () => {
  it("parses a billing plan with string ids and offerings", () => {
    const p = parsePlan({
      id: "42",
      code: "basic_bundle",
      productId: "7",
      productCode: "acme",
      productName: "Acme",
      name: "Basic Bundle",
      trialDays: 14,
      billingInterval: "quarterly",
      basePrice: 9.5,
      currency: "USD",
      comingSoon: false,
      offerings: [
        {
          planId: "42",
          offeringId: "3",
          offeringCode: "seat",
          displayName: "Seat",
          productId: "7",
          productCode: "acme",
          unitsPerPlan: 2,
          settings: { maxDevices: 3 },
          resources: { storage_gb: 10 },
          isActive: true,
        },
        { planId: "42", offeringId: "4", offeringCode: "vault", unitsPerPlan: 1 },
      ],
      isBundle: true,
      isBase: true,
      isAddOn: false,
      isActive: true,
    });
    assert.equal(p.id, "42");
    assert.equal(p.code, "basic_bundle");
    assert.equal(p.productId, "7");
    assert.equal(p.productCode, "acme");
    assert.equal(p.trialDays, 14);
    assert.equal(p.billingInterval, "quarterly");
    assert.equal(p.isBundle, true);
    assert.equal(p.isBase, true);
    assert.equal(p.isAddOn, false);
    assert.equal(p.offerings.length, 2);
    assert.equal(p.offerings[0].offeringCode, "seat");
    assert.equal(p.offerings[0].unitsPerPlan, 2);
    assert.deepEqual(p.offerings[0].resources, { storage_gb: 10 });
    assert.equal(p.offerings[1].offeringCode, "vault");
    assert.deepEqual(p.offerings[1].settings, {});
    assert.equal("addonCode" in p, false);
  });

  it("defaults optional fields", () => {
    const p = parsePlan({
      id: 1,
      code: "pqc",
      productId: 2,
      productCode: "acme",
      name: "PQC",
      billingInterval: "monthly",
      basePrice: 3,
      currency: "USD",
      comingSoon: true,
      isActive: false,
    });
    assert.equal(p.id, "1");
    assert.equal(p.productId, "2");
    assert.deepEqual(p.offerings, []);
    assert.equal(p.trialDays, undefined);
    assert.equal(p.isBundle, false);
    assert.equal(p.comingSoon, true);
    assert.equal(p.isActive, false);
  });
});

describe("BillingApiClient.fetchPlans", () => {
  it("sends surface, platform and quarterly interval", async () => {
    let seen: URL | undefined;
    const fetchImpl: typeof fetch = async (input) => {
      seen = new URL(String(input));
      return new Response(
        JSON.stringify({ success: true, data: [{ id: "5", code: "pqc", billingInterval: "quarterly" }] }),
        { status: 200, headers: { "content-type": "application/json" } },
      );
    };
    const client = new BillingApiClient(
      { apiBaseUrl: "https://billing.example.com", publicKeyPem: "x", storagePrefix: "t" },
      fetchImpl,
    );
    const plans = await client.fetchPlans({
      productId: "7",
      billingInterval: "quarterly",
      surface: "desktop_app",
      platform: "windows",
    });
    assert.ok(seen);
    assert.equal(seen.pathname, "/api/v1/plans");
    assert.equal(seen.searchParams.get("productId"), "7");
    assert.equal(seen.searchParams.get("billingInterval"), "quarterly");
    assert.equal(seen.searchParams.get("surface"), "desktop_app");
    assert.equal(seen.searchParams.get("platform"), "windows");
    assert.equal(seen.searchParams.has("includeInactive"), false);
    assert.equal(plans.length, 1);
    assert.equal(plans[0].code, "pqc");
    assert.equal(plans[0].id, "5");
  });
});

describe("portalHandoffUrl", () => {
  it("joins redirect + one-time token as the portal's `token` param", () => {
    const url = portalHandoffUrl(
      { apiBaseUrl: "https://billing.example.com", publicKeyPem: "x", storagePrefix: "t" },
      { redirectPath: "/subscriptions", ott: "abc" },
    );
    assert.match(url, /\/auth\/handoff/);
    assert.match(url, /[?&]token=abc/);
    assert.doesNotMatch(url, /[?&]ott=/);
    assert.match(url, /redirect=%2Fsubscriptions/);
  });
});
