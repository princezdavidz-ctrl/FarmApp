import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./driver-earnings-workspace.css";

const money = (value) => new Intl.NumberFormat("en-KE", { style: "currency", currency: "KES" }).format(Number(value || 0));
const dateLabel = (value) => value ? new Date(value).toLocaleDateString() : "Date unavailable";

export function DriverEarningsWorkspace() {
  const [summary, setSummary] = useState({});
  const [eligible, setEligible] = useState([]);
  const [records, setRecords] = useState([]);
  const [loading, setLoading] = useState(true);
  const [savingId, setSavingId] = useState("");
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [forms, setForms] = useState({});

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const [eligibleResponse, recordsResponse] = await Promise.all([
        api.get("/crm/admin/driver-earnings/eligible-deliveries", { params: { per_page: 50 } }),
        api.get("/crm/admin/driver-earnings", { params: { per_page: 50 } }),
      ]);
      setEligible(eligibleResponse.data?.data || []);
      setRecords(recordsResponse.data?.data || []);
      setSummary(recordsResponse.data?.summary || {});
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load driver earnings.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);

  const updateForm = (id, field, value) => {
    setForms((current) => ({ ...current, [id]: { ...(current[id] || {}), [field]: value } }));
  };

  const recordFare = async (delivery) => {
    const form = forms[delivery.id] || {};
    if (!form.gross_amount || form.commission_amount === undefined || form.commission_amount === "") {
      setError("Enter both the gross fare and commission amount.");
      return;
    }
    setSavingId(delivery.id);
    setError("");
    setNotice("");
    try {
      await api.post(`/crm/admin/driver-earnings/deliveries/${delivery.id}`, {
        gross_amount: Number(form.gross_amount),
        commission_amount: Number(form.commission_amount),
      });
      setNotice(`Earning recorded for delivery #${delivery.id} and sent for review.`);
      await load();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Could not record this fare.");
    } finally {
      setSavingId("");
    }
  };

  const approve = async (earning) => {
    if (!window.confirm(`Approve ${money(earning.net_amount)} for ${earning.driver_name || "this driver"}?`)) return;
    setSavingId(String(earning.id));
    setError("");
    try {
      await api.patch(`/crm/admin/driver-earnings/${earning.id}/approve`);
      setNotice("Earning approved. It is now awaiting payout.");
      await load();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Could not approve the earning.");
    } finally {
      setSavingId("");
    }
  };

  const markPaid = async (earning) => {
    const reference = window.prompt("Enter the confirmed M-Pesa payout transaction reference. Only continue after the transfer has actually succeeded.");
    if (!reference?.trim()) return;
    setSavingId(String(earning.id));
    setError("");
    try {
      await api.patch(`/crm/admin/driver-earnings/${earning.id}/mark-paid`, { payout_reference: reference.trim() });
      setNotice("Payout reference recorded and earning marked paid.");
      await load();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Could not record the payout.");
    } finally {
      setSavingId("");
    }
  };

  return (
    <section className="driver-earnings-workspace">
      <div className="driver-earnings-heading">
        <div>
          <div className="eyebrow">Driver finance</div>
          <h2>Earnings and payouts</h2>
          <p>Record delivery fares, review driver commission, and reconcile completed payouts.</p>
        </div>
        <button className="ghost-button" type="button" onClick={load} disabled={loading}>↻ Refresh</button>
      </div>

      {error && <div className="driver-finance-alert error" role="alert">{error}</div>}
      {notice && <div className="driver-finance-alert success" role="status">{notice}</div>}

      <div className="driver-finance-summary">
        <article><span>Awaiting review</span><strong>{money(summary.pending_review)}</strong></article>
        <article><span>Approved · unpaid</span><strong>{money(summary.approved_unpaid)}</strong></article>
        <article><span>Paid out</span><strong>{money(summary.paid_total)}</strong></article>
      </div>

      <section className="driver-finance-panel">
        <div className="driver-finance-panel-heading">
          <div><h3>Completed deliveries without fare records</h3><p>Finance must enter the agreed fare and commission for each completed job.</p></div>
          <span>{eligible.length} awaiting entry</span>
        </div>
        {loading ? <p className="driver-finance-empty">Loading completed deliveries…</p> : eligible.length === 0 ? (
          <p className="driver-finance-empty">No completed deliveries are awaiting fare entry.</p>
        ) : eligible.map((delivery) => {
          const form = forms[delivery.id] || {};
          return (
            <article className="driver-fare-entry" key={delivery.id}>
              <div className="driver-fare-details">
                <strong>Delivery #{delivery.id} · {delivery.driver_name || "Driver"}</strong>
                <span>{delivery.driver_phone || "No phone"} · {dateLabel(delivery.completed_at)}</span>
                <span>{delivery.pickup_address || "Pickup unavailable"} → {delivery.destination_address || "Destination unavailable"}</span>
              </div>
              <div className="driver-fare-fields">
                <label>Gross fare (KES)<input type="number" min="0.01" step="0.01" value={form.gross_amount || ""} onChange={(event) => updateForm(delivery.id, "gross_amount", event.target.value)} /></label>
                <label>Commission (KES)<input type="number" min="0" step="0.01" value={form.commission_amount ?? ""} onChange={(event) => updateForm(delivery.id, "commission_amount", event.target.value)} /></label>
                <button className="primary-button" type="button" disabled={savingId === delivery.id} onClick={() => recordFare(delivery)}>{savingId === delivery.id ? "Saving…" : "Record fare"}</button>
              </div>
            </article>
          );
        })}
      </section>

      <section className="driver-finance-panel">
        <div className="driver-finance-panel-heading"><div><h3>Driver earning ledger</h3><p>Approve eligible earnings, then record the external payout reference after settlement.</p></div><span>{records.length} records</span></div>
        {loading ? <p className="driver-finance-empty">Loading earning records…</p> : records.length === 0 ? (
          <p className="driver-finance-empty">No driver earning records have been created yet.</p>
        ) : records.map((earning) => (
          <article className="driver-earning-row" key={earning.id}>
            <div>
              <strong>{earning.driver_name || "Driver"} · Delivery #{earning.transport_request_id}</strong>
              <span>{earning.driver_phone || "No phone"} · {dateLabel(earning.completed_at)}</span>
              <span>Gross {money(earning.gross_amount)} · Commission {money(earning.commission_amount)} · Net {money(earning.net_amount)}</span>
              {earning.payout_reference && <span>Payout ref: {earning.payout_reference}</span>}
            </div>
            <div className="driver-earning-actions">
              <span className={`driver-earning-status ${earning.status}`}>{earning.status.replaceAll("_", " ")}</span>
              {earning.status === "pending_review" && <button className="primary-button" type="button" disabled={savingId === String(earning.id)} onClick={() => approve(earning)}>Approve</button>}
              {earning.status === "approved" && <button className="primary-button" type="button" disabled={savingId === String(earning.id)} onClick={() => markPaid(earning)}>Record payout</button>}
            </div>
          </article>
        ))}
      </section>
      <p className="driver-finance-footnote">This workspace records fares and reconciles payouts. It does not initiate M-Pesa transfers. Mark an earning paid only after Finance confirms the transfer succeeded.</p>
    </section>
  );
}
