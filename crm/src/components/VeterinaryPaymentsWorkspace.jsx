import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./veterinary-payments-workspace.css";

const money = (value, currency = "KES") => new Intl.NumberFormat("en-KE", { style: "currency", currency }).format(Number(value || 0));
const label = (value) => String(value || "unknown").replaceAll("_", " ");
const dateTime = (value) => value ? new Date(value).toLocaleString() : "—";

export function VeterinaryPaymentsWorkspace() {
  const [records, setRecords] = useState([]);
  const [summary, setSummary] = useState({});
  const [filters, setFilters] = useState({ search: "", status: "all", refund_status: "all" });
  const [loading, setLoading] = useState(true);
  const [savingId, setSavingId] = useState("");
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const params = Object.fromEntries(Object.entries(filters).filter(([, value]) => value && value !== "all"));
      const response = await api.get("/crm/admin/veterinary-payments", { params: { ...params, per_page: 50 } });
      setRecords(response.data?.data || []);
      setSummary(response.data?.summary || {});
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load veterinary consultation payments.");
    } finally {
      setLoading(false);
    }
  }, [filters]);

  useEffect(() => { load(); }, [load]);

  const showAudit = async (payment) => {
    try {
      const response = await api.get("/veterinary-appointment-payments/" + payment.id + "/events");
      const events = response.data?.data || [];
      window.alert(events.length
        ? events.map((event) => [
            new Date(event.created_at).toLocaleString(),
            event.actor_name,
            event.event,
            JSON.stringify(event.metadata || {}),
          ].join(" · ")).join("\n")
        : "No audit events have been recorded for this payment.");
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load payment audit history.");
    }
  };

  const recordRefund = async (payment) => {
    const amount = window.prompt(`Enter the amount actually refunded (maximum ${money(payment.amount)}).`, String(payment.amount));
    if (amount === null) return;
    const externalReference = window.prompt("Enter the external M-Pesa/bank refund transaction reference.");
    if (!externalReference?.trim()) return;
    const notes = window.prompt("Add Finance notes confirming how the refund was settled.");
    if (!notes?.trim()) return;
    setSavingId(String(payment.id));
    setError("");
    setNotice("");
    try {
      await api.patch(`/crm/admin/veterinary-payments/${payment.id}/refund`, {
        amount: Number(amount),
        external_reference: externalReference.trim(),
        notes: notes.trim(),
      });
      setNotice(`Refund settlement recorded for invoice ${payment.invoice_number || payment.id}.`);
      await load();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Could not record this refund settlement.");
    } finally {
      setSavingId("");
    }
  };

  return (
    <section className="vet-payments-workspace">
      <header className="vet-payments-heading">
        <div><div className="eyebrow">Veterinary finance</div><h2>Consultation payments & refunds</h2><p>Review verified consultation payments, invoice references and externally settled refunds.</p></div>
        <button className="ghost-button" type="button" onClick={load} disabled={loading}>↻ Refresh</button>
      </header>
      {error && <div className="vet-payments-alert error" role="alert">{error}</div>}
      {notice && <div className="vet-payments-alert success" role="status">{notice}</div>}
      <div className="vet-payments-metrics">
        <article><span>Verified consultation payments</span><strong>{money(summary.paid_kes)}</strong></article>
        <article><span>Refund requests awaiting vet review</span><strong>{summary.refund_requests ?? 0}</strong></article>
        <article><span>Refunds approved for Finance</span><strong>{summary.approved_refunds ?? 0}</strong></article>
        <article><span>Externally recorded refunds</span><strong>{money(summary.refunded_kes)}</strong></article>
      </div>
      <form className="vet-payments-filters" onSubmit={(event) => { event.preventDefault(); load(); }}>
        <label>Search invoice, receipt, farm or clinic<input value={filters.search} onChange={(event) => setFilters((current) => ({ ...current, search: event.target.value }))} placeholder="Invoice, receipt, farm or clinic" /></label>
        <label>Payment status<select value={filters.status} onChange={(event) => setFilters((current) => ({ ...current, status: event.target.value }))}><option value="all">All payments</option><option value="pending">Pending</option><option value="initiated">STK initiated</option><option value="paid">Paid</option><option value="failed">Failed</option><option value="partially_refunded">Partially refunded</option><option value="refunded">Refunded</option></select></label>
        <label>Refund status<select value={filters.refund_status} onChange={(event) => setFilters((current) => ({ ...current, refund_status: event.target.value }))}><option value="all">All refund states</option><option value="none">No refund</option><option value="requested">Requested</option><option value="approved">Approved</option><option value="rejected">Rejected</option><option value="partially_refunded">Partially refunded</option><option value="refunded">Refunded</option></select></label>
        <button className="primary-button" type="submit">Apply filters</button>
      </form>
      <section className="vet-payments-panel">
        <div className="vet-payments-panel-heading"><div><h3>Consultation payment ledger</h3><p>Only provider-verified M-Pesa payments are marked paid. Refunds require veterinarian approval and a Finance settlement reference.</p></div><span>{records.length} records</span></div>
        {loading ? <p className="vet-payments-empty">Loading consultation payments…</p> : records.length === 0 ? <p className="vet-payments-empty">No consultation payments match these filters.</p> : records.map((payment) => (
          <article className="vet-payment-row" key={payment.id}>
            <div className="vet-payment-main">
              <div><strong>{payment.invoice_number || `Payment #${payment.id}`} · {payment.service || "Consultation"}</strong><span>{payment.farm_name || payment.farm || "Farm"} · {payment.clinic || "Clinic"}</span><span>{payment.provider_name || payment.veterinarian_name || "Veterinarian"} · {dateTime(payment.paid_at || payment.created_at)}</span><span>Receipt: {payment.mpesa_receipt || "Not yet verified"} · {payment.phone || "No payer phone"}</span></div>
              <div className="vet-payment-amount"><strong>{money(payment.amount, payment.currency)}</strong><span className={`vet-payment-status ${payment.status}`}>{label(payment.status)}</span><span>Refund: {label(payment.refund_status)}</span></div>
            </div>
            {payment.refund_reason && <p className="vet-payment-reason"><strong>Refund reason:</strong> {payment.refund_reason}</p>}
            {payment.refund_review_note && <p className="vet-payment-reason"><strong>Veterinarian review:</strong> {payment.refund_review_note}</p>}
            {payment.refund_status === "approved" && <div className="vet-payment-actions"><span>Approved for Finance processing. Record only after the external refund has settled.</span><button className="primary-button" type="button" disabled={savingId === String(payment.id)} onClick={() => recordRefund(payment)}>{savingId === String(payment.id) ? "Saving…" : "Record external refund"}</button></div>}
            {payment.refund_external_reference && <p className="vet-payment-reason">Refund reference: {payment.refund_external_reference} · {dateTime(payment.refunded_at)}</p>}
            <button className="ghost-button" type="button" onClick={() => showAudit(payment)}>View audit history</button>
          </article>
        ))}
      </section>
    </section>
  );
}
