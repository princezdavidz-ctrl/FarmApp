import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./global-payment-reconciliation.css";

const money = (amount, currency) => new Intl.NumberFormat("en-KE", {
  style: "currency", currency: currency || "KES", maximumFractionDigits: 2,
}).format(Number(amount || 0));

const initialResolution = {
  resolution: "confirmed_not_paid",
  evidence_type: "provider_query",
  evidence_reference: "",
  notes: "",
};

export function GlobalPaymentReconciliation() {
  const [items, setItems] = useState([]);
  const [callbackEvents, setCallbackEvents] = useState([]);
  const [eventSummary, setEventSummary] = useState({ received: 0, retryable_failures: 0, manual_review: 0, paid: 0 });
  const [operationalAlerts, setOperationalAlerts] = useState([]);
  const [summary, setSummary] = useState({ pending: 0, failed: 0, paid: 0 });
  const [meta, setMeta] = useState({ current_page: 1, last_page: 1, total: 0 });
  const [status, setStatus] = useState("pending");
  const [searchInput, setSearchInput] = useState("");
  const [search, setSearch] = useState("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [resolvingId, setResolvingId] = useState(null);
  const [form, setForm] = useState(initialResolution);
  const [notice, setNotice] = useState("");

  const load = useCallback(async (page = 1) => {
    setLoading(true);
    setError("");
    try {
      const [response, eventResponse] = await Promise.all([
        api.get("/crm/admin/payment-reconciliation", {
          params: { status, search: search || undefined, page, per_page: 25 },
        }),
        api.get("/crm/admin/mpesa-callback-events", {
          params: { outcome: "all", search: search || undefined, per_page: 10 },
        }),
      ]);
      const eventPayload = eventResponse.data?.data || {};
      setCallbackEvents(eventPayload.items || []);
      setEventSummary(eventPayload.summary || { received: 0, retryable_failures: 0, manual_review: 0, paid: 0 });
      setOperationalAlerts(eventPayload.alerts || []);
      const payload = response.data?.data || {};
      setItems(payload.items || []);
      setMeta(payload.meta || { current_page: 1, last_page: 1, total: 0 });
      setSummary(payload.summary || { pending: 0, failed: 0, paid: 0 });
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load payment reconciliation records.");
    } finally {
      setLoading(false);
    }
  }, [status, search]);

  useEffect(() => { load(1); }, [load]);

  const resolveAsNotPaid = async (payment) => {
    if (!form.evidence_reference.trim() || form.notes.trim().length < 10) {
      setError("Enter an evidence reference and at least 10 characters of reconciliation notes.");
      return;
    }
    if (!window.confirm("Record this payment as not paid? This will mark it failed and write an audit entry. It cannot be used to mark a payment successful.")) return;
    setResolvingId(payment.id);
    setError("");
    setNotice("");
    try {
      await api.post(`/crm/admin/payments/${payment.id}/reconcile`, {
        ...form,
        evidence_reference: form.evidence_reference.trim(),
        notes: form.notes.trim(),
      });
      setNotice(`Payment ${payment.id} was recorded as not paid. The evidence is preserved in the farm audit log.`);
      setForm(initialResolution);
      setItems((current) => current.filter((item) => item.id !== payment.id));
      const remaining = Math.max(0, Number(meta.total || 0) - 1);
      const lastAvailablePage = Math.max(1, Math.ceil(remaining / 25));
      await load(Math.max(1, Math.min(meta.current_page || 1, lastAvailablePage)));
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to resolve this payment. Refresh the queue and review its current status.");
    } finally {
      setResolvingId(null);
    }
  };

  return (
    <section className="global-payment-reconciliation">
      <div className="global-admin-heading">
        <div><span className="eyebrow">Agricore · Global administration</span><h1>Payment reconciliation</h1><p>Investigate unresolved M-Pesa payments and retain evidence for every manual resolution.</p></div>
        <button className="primary-button" type="button" onClick={() => load(meta.current_page)} disabled={loading}>{loading ? "Refreshing…" : "Refresh queue"}</button>
      </div>

      <div className="global-admin-kpis">
        <article className="panel-card global-admin-kpi"><span>Pending / initiated</span><strong>{summary.pending}</strong><small>{summary.pending_over_15m || 0} over 15m · {summary.pending_over_1h || 0} over 1h · {summary.pending_over_24h || 0} over 24h</small></article>
        <article className="panel-card global-admin-kpi"><span>Failed</span><strong>{summary.failed}</strong><small>Provider rejection or audited resolution</small></article>
        <article className="panel-card global-admin-kpi"><span>Paid</span><strong>{summary.paid}</strong><small>Settled through verified payment flow</small></article>
      </div>

      <section className="panel-card global-payment-panel">
        <div className="global-admin-heading">
          <div><h2>M-Pesa callback activity</h2><p>Authenticated callback events, verification failures, duplicate deliveries and settlement outcomes. Raw callback payloads are not stored.</p></div>
        </div>
        {operationalAlerts.length > 0 && <div className="global-mpesa-alerts" role="status" aria-live="polite">
          {operationalAlerts.map((alert) => <article className={`global-mpesa-alert severity-${alert.severity}`} key={alert.code}>
            <div><strong>{alert.title}</strong><span>{alert.message}</span><small>Window: {alert.window} · {alert.recommended_action}</small></div>
            <span className="global-mpesa-alert-severity">{alert.severity}</span>
          </article>)}
        </div>}
        <div className="global-admin-kpis">
          <article className="panel-card global-admin-kpi"><span>Callbacks received</span><strong>{eventSummary.received}</strong></article>
          <article className="panel-card global-admin-kpi"><span>Verification retries</span><strong>{eventSummary.retryable_failures}</strong></article>
          <article className="panel-card global-admin-kpi"><span>Manual review</span><strong>{eventSummary.manual_review}</strong></article>
          <article className="panel-card global-admin-kpi"><span>Settled callbacks</span><strong>{eventSummary.paid}</strong></article>
        </div>
        {callbackEvents.length === 0 ? <div className="global-admin-empty">No callback events match this search.</div> : (
          <div className="global-payment-list">
            {callbackEvents.map((event) => <article className="global-payment-record" key={event.id}>
              <div className="global-payment-record-heading">
                <div><strong>{event.event_type.replaceAll("_", " ")}</strong><span>{event.payment_type || "Unmatched payment"}{event.payment_id ? ` · Payment #${event.payment_id}` : ""}</span></div>
                <span className={`global-payment-status status-${event.outcome}`}>{event.outcome.replaceAll("_", " ")}</span>
              </div>
              <div className="global-payment-details">
                <div><small>Recorded</small><strong>{event.created_at ? new Date(event.created_at).toLocaleString() : "Unknown"}</strong></div>
                <div><small>Provider result</small><strong>{event.provider_result_code ?? "Not available"}</strong></div>
                <div><small>Receipt</small><strong>{event.receipt_reference || "Not recorded"}</strong></div>
                <div><small>Checkout reference</small><strong>{event.checkout_request_id || "Not matched"}</strong></div>
              </div>
              <p className="global-payment-description">{event.message}</p>
            </article>)}
          </div>
        )}
      </section>

      <section className="panel-card global-payment-panel">
        <div className="global-payment-toolbar">
          <div className="global-payment-filters" role="group" aria-label="Payment status filter">
            {["pending", "failed", "all"].map((value) => <button key={value} type="button" className={status === value ? "selected" : ""} onClick={() => setStatus(value)}>{value === "pending" ? "Pending" : value === "failed" ? "Failed" : "All records"}</button>)}
          </div>
          <form className="global-payment-search" onSubmit={(event) => { event.preventDefault(); setSearch(searchInput.trim()); }}>
            <input value={searchInput} onChange={(event) => setSearchInput(event.target.value)} placeholder="Farm, payer, phone or transaction reference" aria-label="Search payments" />
            <button className="secondary-button" type="submit">Search</button>
            {search && <button className="filter-button" type="button" onClick={() => { setSearchInput(""); setSearch(""); }}>Clear</button>}
          </form>
        </div>

        {error && <p className="global-payment-error" role="alert">{error}</p>}
        {notice && <p className="global-payment-notice" role="status">{notice}</p>}
        {loading && !items.length ? <div className="global-admin-state"><h2>Loading payment queue</h2><p>Retrieving payment references and current statuses.</p></div>
          : items.length === 0 ? <div className="global-admin-empty">No payments match this queue and search.</div>
          : <div className="global-payment-list">{items.map((payment) => <article className="global-payment-record" key={payment.id}>
            <div className="global-payment-record-heading"><div><strong>{payment.farm_name}</strong><span>{payment.payer_name || payment.payer_email || "Payer unavailable"} · {payment.phone || "No phone recorded"}</span></div><span className={`global-payment-status status-${payment.status}`}>{payment.status}</span></div>
            <div className="global-payment-details">
              <div><small>Amount</small><strong>{money(payment.amount, payment.currency)}</strong></div>
              <div><small>Plan</small><strong>{payment.plan_code || "Not recorded"}</strong></div>
              <div><small>Initiated</small><strong>{payment.created_at ? new Date(payment.created_at).toLocaleString() : "Unknown"}</strong></div>
              <div><small>Payment ID</small><strong>{payment.id}</strong></div>
              <div><small>Age</small><strong>{payment.age_minutes == null ? "Unknown" : payment.age_minutes < 60 ? `${payment.age_minutes} min` : payment.age_minutes < 1440 ? `${Math.floor(payment.age_minutes / 60)}h ${payment.age_minutes % 60}m` : `${Math.floor(payment.age_minutes / 1440)}d ${Math.floor((payment.age_minutes % 1440) / 60)}h`}</strong></div>
            </div>
            <dl className="global-payment-references">
              <div><dt>Checkout request</dt><dd>{payment.checkout_request_id || "Not returned"}</dd></div>
              <div><dt>Merchant request</dt><dd>{payment.merchant_request_id || "Not returned"}</dd></div>
              <div><dt>M-Pesa receipt</dt><dd>{payment.mpesa_receipt || "Not recorded"}</dd></div>
            </dl>
            {payment.result_description && <p className="global-payment-description">{payment.result_description}</p>}
            {["pending", "initiated"].includes(payment.status) && <details className="global-payment-resolution">
              <summary>Record verified outcome: not paid</summary>
              <p>Use this only after confirming with Safaricom or reliable customer/support evidence that no payment was received. This workflow cannot mark a payment as paid.</p>
              <div className="global-payment-resolution-fields">
                <label>Evidence source<select value={form.evidence_type} onChange={(event) => setForm((current) => ({ ...current, evidence_type: event.target.value }))}><option value="provider_query">Safaricom transaction query</option><option value="provider_rejection">Safaricom rejection</option></select></label>
                <label>Evidence reference<input value={form.evidence_reference} onChange={(event) => setForm((current) => ({ ...current, evidence_reference: event.target.value }))} placeholder="Provider query ID or support case reference" maxLength={255} /></label>
                <label className="global-payment-notes">Reconciliation notes<textarea value={form.notes} onChange={(event) => setForm((current) => ({ ...current, notes: event.target.value }))} placeholder="Record what was checked, when, and why this confirms the payment was not received." minLength={10} maxLength={2000} rows={3} /></label>
              </div>
              <button className="primary-button" type="button" disabled={resolvingId === payment.id} onClick={() => resolveAsNotPaid(payment)}>{resolvingId === payment.id ? "Saving audit record…" : "Confirm not paid"}</button>
            </details>}
          </article>)}</div>}
        <div className="global-payment-pagination"><span>{meta.total || 0} records · Page {meta.current_page || 1} of {meta.last_page || 1}</span><div><button className="secondary-button" type="button" disabled={loading || meta.current_page <= 1} onClick={() => load(meta.current_page - 1)}>Previous</button><button className="secondary-button" type="button" disabled={loading || meta.current_page >= meta.last_page} onClick={() => load(meta.current_page + 1)}>Next</button></div></div>
      </section>
      <p className="global-payment-safety-note">Payment success is never entered manually here. Successful subscription activation must continue through the verified Safaricom callback flow. Every manual unsuccessful resolution is recorded in the farm audit log.</p>
    </section>
  );
}
