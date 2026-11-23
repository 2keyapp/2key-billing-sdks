import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import { normalizeApiBaseUrl } from "./config.ts";
import { TwoKeyError } from "./errors.ts";
import {
  LicenseProcessor,
  allSubscriptionsEnded,
  isOrganizationManaged,
  licenseAllowsDevice,
  licenseListsSki,
  mergeLicenses,
  organizationPaidSubscriptions,
  parseLicenseClaims,
  splitLicenses,
  type LicensePayload,
} from "./license.ts";
import { OfferingCatalog } from "./offering-catalog.ts";

const here = dirname(fileURLToPath(import.meta.url));
const fixtures = join(here, "../../../../../../conformance/fixtures");

function readFixture<T = Record<string, unknown>>(name: string): T {
  return JSON.parse(readFileSync(join(fixtures, name), "utf8")) as T;
}

function fixtureClaims(name: string): Record<string, unknown> {
  return readFixture<{ claims: Record<string, unknown> }>(name).claims;
}

type ExpectedCase = {
  name: string;
  licenses: { file: string; subscriptions?: string[] }[];
  catalog: { host: string | null } | null;
  expected: {
    plans: Record<string, number>;
    offerings: Record<string, number>;
    resources: Record<string, number>;
    offeringCount: Record<string, number>;
    resourceAmount: Record<string, number>;
    holdsPlan: Record<string, boolean>;
    holds: Record<string, boolean>;
    sources: Record<string, string[]>;
    expiry: Record<string, number | null>;
    allSubscriptionsEnded: boolean;
    subscriptionIds?: string[];
    deviceSkis?: string[];
    payingPartyId?: string;
  };
};

const expectedDoc = readFixture<{ now: number; catalogFile: string; cases: ExpectedCase[] }>(
  "license_v4_expected.json",
);
const catalog = OfferingCatalog.parse(
  readFileSync(join(fixtures, expectedDoc.catalogFile), "utf8"),
);

function caseLicense(spec: { file: string; subscriptions?: string[] }): LicensePayload {
  const claims = structuredClone(fixtureClaims(spec.file));
  if (spec.subscriptions) {
    const only = spec.subscriptions;
    claims.subscriptions = (claims.subscriptions as { subscription_id: string }[]).filter((s) =>
      only.includes(s.subscription_id),
    );
  }
  return parseLicenseClaims(claims);
}

for (const c of expectedDoc.cases) {
  test(`license v4 conformance: ${c.name}`, () => {
    const payload = mergeLicenses(c.licenses.map(caseLicense));
    const host = c.catalog?.host;
    const processor = new LicenseProcessor(payload, {
      catalog: c.catalog == null ? undefined : host ? catalog.forHost(host) : catalog,
      clock: () => expectedDoc.now,
    });
    const e = c.expected;
    assert.deepEqual(processor.plans(), e.plans);
    assert.deepEqual(processor.offerings(), e.offerings);
    assert.deepEqual(processor.resources(), e.resources);
    for (const [code, n] of Object.entries(e.offeringCount)) {
      assert.equal(processor.offeringCount(code), n, `offeringCount ${code}`);
    }
    for (const [key, n] of Object.entries(e.resourceAmount)) {
      assert.equal(processor.resourceAmount(key), n, `resourceAmount ${key}`);
    }
    for (const [code, v] of Object.entries(e.holdsPlan)) {
      assert.equal(processor.holdsPlan(code), v, `holdsPlan ${code}`);
    }
    for (const [code, v] of Object.entries(e.holds)) {
      assert.equal(processor.holds(code), v, `holds ${code}`);
    }
    for (const [code, ids] of Object.entries(e.sources)) {
      assert.deepEqual(
        processor.sources(code).map((s) => s.subscriptionId),
        ids,
        `sources ${code}`,
      );
    }
    for (const [code, unix] of Object.entries(e.expiry)) {
      assert.equal(processor.expiryFor(code), unix, `expiryFor ${code}`);
    }
    assert.equal(allSubscriptionsEnded(payload, expectedDoc.now), e.allSubscriptionsEnded);
    if (e.subscriptionIds) {
      assert.deepEqual(
        payload.subscriptions.map((s) => s.subscriptionId),
        e.subscriptionIds,
      );
    }
    if (e.deviceSkis) {
      assert.deepEqual(
        payload.devices.map((d) => d.ski),
        e.deviceSkis,
      );
    }
    if (e.payingPartyId) assert.equal(payload.payingParty.id, e.payingPartyId);
  });
}

test("normalizeApiBaseUrl strips /api/v1", () => {
  assert.equal(
    normalizeApiBaseUrl("https://billing.example.com/api/v1/"),
    "https://billing.example.com",
  );
});

test("v4 fixture claims parse", () => {
  const payload = parseLicenseClaims(fixtureClaims("license_payload_v4.json"));
  assert.equal(payload.payloadVersion, 4);
  assert.equal(payload.payingParty.id, "pp_acme_1");
  assert.equal(payload.payingParty.organizationName, "Acme Personal");
  assert.equal(payload.usingParty.identitySubject, "user-1");
  assert.equal(payload.usingParty.memberId, "member-1");
  assert.deepEqual(
    payload.devices.map((d) => d.ski),
    ["ski-laptop", "ski-office"],
  );
  assert.equal(payload.devices[0]?.friendlyName, "Laptop");
  assert.equal(payload.subscriptions.length, 5);
  const bundle = payload.subscriptions[1]!;
  assert.deepEqual(bundle.product, { code: "acme", name: "Acme" });
  assert.deepEqual(bundle.plan, { code: "pro_bundle", name: "Pro Bundle", isBundle: true });
  assert.equal(bundle.quantity, 2);
  assert.equal(bundle.billingInterval, "annual");
  assert.deepEqual(bundle.offerings, { base: 2, storage: 4 });
  assert.deepEqual(bundle.resources, { disk_space_gb: 40 });
  assert.equal(bundle.validUntilUnix, 4000000000);
});

test("payload versions other than 4 are refused", () => {
  for (const version of [1, 3, 5]) {
    const claims = { ...fixtureClaims("license_payload_v4.json"), payload_version: version };
    assert.throws(
      () => parseLicenseClaims(claims),
      (e: unknown) =>
        e instanceof TwoKeyError &&
        e.code === "license_malformed" &&
        e.message.includes(`payload_version ${version}`),
    );
  }
});

test("sources expose plan code and bundle flag", () => {
  const payload = parseLicenseClaims(fixtureClaims("license_payload_v4.json"));
  const processor = new LicenseProcessor(payload, { clock: () => expectedDoc.now });
  const storage = processor.sources("storage");
  assert.equal(storage.length, 1);
  assert.equal(storage[0]?.plan.code, "pro_bundle");
  assert.equal(storage[0]?.plan.isBundle, true);
  assert.equal(processor.sources("base")[0]?.plan.isBundle, false);
});

test("processor follows the clock", () => {
  const payload = parseLicenseClaims(fixtureClaims("license_payload_v4.json"));
  let now = expectedDoc.now;
  const processor = new LicenseProcessor(payload, { clock: () => now });
  assert.equal(processor.offeringCount("storage"), 4);
  now = 4000000000;
  assert.equal(processor.offeringCount("storage"), 0);
  assert.equal(processor.offeringCount("base"), 3);
});

test("organization-paid subscriptions and device matching", () => {
  const merged = mergeLicenses([
    parseLicenseClaims(fixtureClaims("license_payload_v4.json")),
    parseLicenseClaims(fixtureClaims("license_payload_v4_org.json")),
  ]);
  assert.deepEqual(
    organizationPaidSubscriptions(merged).map((s) => s.subscriptionId),
    ["sub_storage_org"],
  );
  assert.equal(isOrganizationManaged(merged), false);
  assert.equal(licenseListsSki(merged, "ski-desk"), true);
  assert.equal(licenseListsSki(merged, "ski-other"), false);
  assert.equal(licenseAllowsDevice(merged, "ski-other"), false);
  assert.equal(licenseAllowsDevice({ ...merged, devices: [] }, "ski-other"), true);
  assert.equal(licenseListsSki(null, "ski-desk"), false);
});

test("splitLicenses takes one license per line", () => {
  assert.deepEqual(splitLicenses(" a.b.c\r\n\nd.e.f \n"), ["a.b.c", "d.e.f"]);
});
