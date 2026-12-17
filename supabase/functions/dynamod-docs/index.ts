import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

// READ ONLY toward Dynamod (GET only). For every quotation the workboard has sent, find the invoice made from it and the receipts that paid
// that invoice, and keep them in clearance_dynamod_docs so every screen can show them. Needs a signed-in staff session (verify_jwt).
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...CORS, "Content-Type": "application/json" } });
const env = (k: string) => Deno.env.get(k) ?? "";
const FROM_DAY = "2026-12-16"; // first live day; nothing earlier is the workboard's
const MIN_GAP_MS = 4 * 60 * 1000;

async function get(path: string): Promise<any> {
  const res = await fetch(env("DYNAMOD_BASE_URL").replace(/\/$/, "") + path, {
    headers: { Authorization: "Basic " + btoa(`${env("DYNAMOD_USER")}:${env("DYNAMOD_PASS")}`), Accept: "application/json" },
    signal: AbortSignal.timeout(20000),
  });
  const text = await res.text();
  let d: any = null;
  try { d = JSON.parse(text); } catch { /* not JSON */ }
  if (!res.ok || d?.ResponseStatus?.ErrorCode) throw new Error(`Dynamod ${res.status} on ${path.split("?")[0]}: ${d?.ResponseStatus?.Message || text.slice(0, 200)}`);
  return d ?? {};
}
const list = (r: any, key: string): any[] => r?.[key] ?? r?.Data?.[key] ?? [];
const when = (v: unknown) => {
  const m = typeof v === "string" ? v.match(/\/Date\((-?\d+)/) : null;
  return m ? Number(m[1]) : Date.parse(String(v ?? "")) || 0;
};
const up = (v: unknown) => String(v ?? "").trim().toUpperCase();

// Receipts have no date filter: find which end of the page list is newest and read back to FROM_DAY.
async function receiptsSince(from: number) {
  const cache = new Map<number, any[]>();
  const page = async (n: number) => {
    if (!cache.has(n)) cache.set(n, list(await get(`/CustomerReceipts/simple/page/${n}`), "Receipts"));
    return cache.get(n)!;
  };
  const newest = (a: any[]) => Math.max(0, ...a.map((x) => when(x.DocumentHeader?.DocumentDate)));
  const oldest = (a: any[]) => Math.min(...a.map((x) => when(x.DocumentHeader?.DocumentDate)));
  const first = await page(1);
  if (!first.length) return [];
  const second = await page(2);
  const ascending = second.length > 0 && newest(second) > newest(first);
  let n = 1;
  if (ascending) {
    let lo = 2, hi = 4;
    while ((await page(hi)).length && hi < 100000) { lo = hi; hi *= 2; }
    while (hi - lo > 1) { const mid = (lo + hi) >> 1; if ((await page(mid)).length) lo = mid; else hi = mid; }
    n = lo;
  }
  const out: any[] = [];
  for (let i = 0; i < 25 && n >= 1; i++) {
    const a = await page(n);
    if (!a.length) break;
    out.push(...a);
    if (oldest(a) < from) break;
    n += ascending ? -1 : 1;
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const db = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"));
  const t0 = Date.now();
  try {
    const body = await req.json().catch(() => ({}));
    const { data: last } = await db.from("clearance_dynamod_docs").select("checked_at").order("checked_at", { ascending: false }).limit(1).maybeSingle();
    if (!body?.force && last && t0 - Date.parse(last.checked_at) < MIN_GAP_MS) return json({ ok: true, skipped: "checked a moment ago", checked_at: last.checked_at });

    // Every quotation number the workboard has sent, with the receipt / quotation it belongs to
    const { data: st, error } = await db.from("clearance_state").select("sales:data->sales,quotes:data->quotes");
    if (error) throw new Error("Could not read workboard data: " + error.message);
    const mine = new Map<string, string>();
    for (const row of st ?? []) {
      for (const s of Array.isArray(row.sales) ? row.sales : []) if (s?.dm?.status === "pushed" && s.dm.no) mine.set(up(s.dm.no), s.no);
      for (const q of Array.isArray(row.quotes) ? row.quotes : []) if (q?.dm?.status === "pushed" && q.dm.no) mine.set(up(q.dm.no), q.no);
    }
    if (!mine.size) return json({ ok: true, count: 0 });

    const from = Date.parse(FROM_DAY + "T00:00:00+08:00");
    const range = `${FROM_DAY}/${new Date(Date.now() + 2 * 86400000).toISOString().slice(0, 10)}`;
    const invoices: any[] = [];
    let lastFirst = "";
    for (let p = 1; p <= 40; p++) {
      const a = list(await get(`/CustomerInvoices/simple/EditDate/${range}?Page=${p}`), "Invoices");
      const key = up(a[0]?.DocumentHeader?.AcCusInvoiceMID);
      if (!a.length || key === lastFirst) break;
      lastFirst = key;
      invoices.push(...a);
    }
    if (invoices[0]) console.log("invoice sample", JSON.stringify({ header: Object.keys(invoices[0].DocumentHeader ?? {}), detail: invoices[0].DocumentDetails?.[0] && { match: invoices[0].DocumentDetails[0].MatchDocumentNo, type: invoices[0].DocumentDetails[0].MatchType } }));

    const byQuote = new Map<string, any[]>();
    for (const i of invoices) {
      const seen = new Set<string>();
      for (const d of i.DocumentDetails ?? []) {
        const q = up(d.MatchDocumentNo);
        if (!mine.has(q) || seen.has(q)) continue;
        seen.add(q);
        if (!byQuote.has(q)) byQuote.set(q, []);
        byQuote.get(q)!.push({
          no: i.DocumentHeader?.AcCusInvoiceMID,
          total: Number(i.DocumentHeader?.DocumentFinalAmount) || 0,
          voided: !!i.DocumentHeader?.VoidedBy,
        });
      }
    }
    const liveInv = new Set([...byQuote.values()].flat().filter((i) => !i.voided).map((i) => up(i.no)));
    const rcpByInv = new Map<string, any[]>();
    if (liveInv.size) {
      for (const r of await receiptsSince(from)) {
        for (const d of r.DocumentDetails ?? []) {
          const inv = up(d.MatchDocumentNo);
          if (!liveInv.has(inv)) continue;
          if (!rcpByInv.has(inv)) rcpByInv.set(inv, []);
          rcpByInv.get(inv)!.push({
            no: r.DocumentHeader?.AcCusReceiptMID,
            amount: Number(d.ItemCurrencyAppliedAmount ?? d.ItemCurrencyAmount) || 0,
            methods: (r.DocumentPaymentDetails ?? []).map((p: any) => p.AcPaymentCode ?? p.AcPaymentMethodID).filter(Boolean),
          });
        }
      }
    }

    const now = new Date().toISOString();
    const rows = [...mine].map(([q, ref]) => {
      const inv = byQuote.get(q) ?? [];
      const live = inv.filter((i) => !i.voided);
      const seen = new Set<string>();
      const rec = live.flatMap((i) => rcpByInv.get(up(i.no)) ?? []).filter((r) => !seen.has(up(r.no)) && seen.add(up(r.no)));
      const total = live.reduce((s, i) => s + i.total, 0);
      const paid = Math.round(rec.reduce((s, r) => s + r.amount, 0) * 100) / 100;
      const status = !live.length ? "no invoice" : paid <= 0 ? "not paid" : paid + 0.009 < total ? "deposit" : "paid";
      return { quotation_no: q, ref, invoices: inv, receipts: rec, total, paid, status, checked_at: now };
    });
    const { error: e2 } = await db.from("clearance_dynamod_docs").upsert(rows);
    if (e2) throw new Error("Could not save: " + e2.message);
    const out = { ok: true, count: rows.length, invoiced: rows.filter((r) => r.status !== "no invoice").length, ms: Date.now() - t0, invoices_read: invoices.length };
    console.log("dynamod-docs", JSON.stringify(out));
    return json(out);
  } catch (e) {
    console.log("dynamod-docs error", (e as Error).message);
    return json({ ok: false, error: (e as Error).message }, 500);
  }
});
