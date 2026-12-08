import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./global-admin-dashboard.css";

const count = (value) => new Intl.NumberFormat().format(Number(value || 0));
const kes = (value) => new Intl.NumberFormat("en-KE", { style: "currency", currency: "KES", maximumFractionDigits: 0 }).format(Number(value || 0));

export function GlobalSubscriptionsDashboard() {
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [planEdits, setPlanEdits] = useState({});
  const [savingPlanId, setSavingPlanId] = useState(null);

  const savePlanLifecycle = async (plan) => {
    const edit = planEdits[plan.id] || {};
    const durationDays = Number(edit.duration_days ?? plan.duration_days);
    const graceDays = Number(edit.grace_period_days ?? plan.grace_period_days);
    if (!Number.isInteger(durationDays) || durationDays < 1 || durationDays > 3650
      || !Number.isInteger(graceDays) || graceDays < 0 || graceDays > 90) {
      setError("Plan term must be 1–3,650 days and grace period must be 0–90 days.");
      return;
    }
    setSavingPlanId(plan.id);
    setError("");
    try {
      await api.patch(`/subscription-plans/${plan.id}`, {
        duration_days: durationDays,
        grace_period_days: graceDays,
      });
      setPlanEdits((current) => ({ ...current, [plan.id]: { duration_days: durationDays, grace_period_days: graceDays } }));
      await load();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to update the subscription term.");
    } finally {
      setSavingPlanId(null);
    }
  };

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await api.get("/crm/admin/subscriptions");
      setData(response.data?.data || null);
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load platform subscription records.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);

  if (loading && !data) return <section className="panel-card global-admin-state"><h2>Loading subscription records</h2><p>Collecting plan assignments and payment history across farms.</p></section>;
  if (error && !data) return <section className="panel-card global-admin-state"><h2>Subscription records unavailable</h2><p>{error}</p><button className="primary-button" onClick={load} type="button">Try again</button></section>;
  if (!data) return null;

  const summary = data.summary || {};
  return (
    <section className="global-admin-dashboard">
      <div className="global-admin-heading">
        <div><span className="eyebrow">Agricore · Billing administration</span><h1>Subscription Management</h1><p>Review plan availability, farm plan assignments and payment activity.</p></div>
        <button className="primary-button" type="button" onClick={load} disabled={loading}>{loading ? "Refreshing..." : "Refresh records"}</button>
      </div>
      <div className="global-admin-kpis">
        <article className="panel-card global-admin-kpi"><span>Registered farms</span><strong>{count(summary.farms_total)}</strong><small>Across all Agricore accounts</small></article>
        <article className="panel-card global-admin-kpi"><span>Plan assigned</span><strong>{count(summary.farms_with_plan)}</strong><small>{count(summary.farms_without_plan)} farms without a plan assignment</small></article>
        <article className="panel-card global-admin-kpi"><span>Paid revenue</span><strong>{kes(summary.paid_revenue_kes)}</strong><small>Successful KES payments only</small></article>
        <article className="panel-card global-admin-kpi"><span>Payment attention</span><strong>{count(Number(summary.pending_payments || 0) + Number(summary.failed_payments || 0))}</strong><small>{count(summary.pending_payments)} pending · {count(summary.failed_payments)} failed</small></article>
        <article className="panel-card global-admin-kpi"><span>Subscription health</span><strong>{count(summary.farms_subscription_active)}</strong><small>{count(summary.farms_in_grace)} in grace · {count(summary.farms_expired)} expired · {count(summary.legacy_subscription_records)} legacy</small></article>
      </div>

      <div className="global-admin-grid">
        <section className="panel-card global-admin-panel">
          <div className="global-admin-panel-heading"><div><span className="eyebrow">Plan catalogue</span><h2>Available subscription plans</h2></div></div>
          {data.plans?.length ? <div className="global-admin-plan-list">{data.plans.map((plan) => <div className="global-admin-plan" key={plan.id}><div><strong>{plan.name}</strong><small>{plan.code}</small><div className="global-admin-plan-term"><label><span>Term days</span><input type="number" min="1" max="3650" value={planEdits[plan.id]?.duration_days ?? plan.duration_days} onChange={(event) => setPlanEdits((current) => ({ ...current, [plan.id]: { ...current[plan.id], duration_days: event.target.value } }))} disabled={savingPlanId === plan.id}/></label><label><span>Grace days</span><input type="number" min="0" max="90" value={planEdits[plan.id]?.grace_period_days ?? plan.grace_period_days} onChange={(event) => setPlanEdits((current) => ({ ...current, [plan.id]: { ...current[plan.id], grace_period_days: event.target.value } }))} disabled={savingPlanId === plan.id}/></label><button className="secondary-button" type="button" onClick={() => savePlanLifecycle(plan)} disabled={savingPlanId === plan.id}>{savingPlanId === plan.id ? "Saving…" : "Save term"}</button></div></div><div className="global-admin-plan-price">{kes(plan.amount)} <span>{plan.currency}</span></div><span className={plan.active ? "global-admin-status status-active" : "global-admin-status"}>{plan.active ? "Available" : "Inactive"}</span></div>)}</div> : <p className="global-admin-empty">No subscription plans have been configured.</p>}
        </section>
        <section className="panel-card global-admin-panel">
          <div className="global-admin-panel-heading"><div><span className="eyebrow">Catalogue status</span><h2>Plan availability</h2></div></div>
          <div className="global-admin-role-list">
            <div><span>Active plans</span><strong>{count(summary.active_plans)}</strong></div>
            <div><span>Inactive plans</span><strong>{count(summary.inactive_plans)}</strong></div>
            <div><span>Farms with assigned plan</span><strong>{count(summary.farms_with_plan)}</strong></div>
            <div><span>Farms without assigned plan</span><strong>{count(summary.farms_without_plan)}</strong></div>
          </div>
        </section>
      </div>

      <section className="panel-card global-admin-panel global-admin-farms">
        <div className="global-admin-panel-heading"><div><span className="eyebrow">Farm billing overview</span><h2>Subscription assignments and payments</h2><p>Plan assignment is shown separately from payment status; an assigned plan alone does not prove payment.</p></div></div>
        {data.farms?.length ? <div className="global-admin-table-wrap"><table className="global-admin-table"><thead><tr><th>Farm</th><th>Owner</th><th>Assigned plan</th><th>Subscription term</th><th>Payments</th><th>Paid (KES)</th><th>Latest payment</th></tr></thead><tbody>
          {data.farms.map((farm) => <tr key={farm.farm_id}><td><strong>{farm.farm_name}</strong></td><td>{farm.owner?.name || "Not assigned"}<small>{farm.owner?.email || ""}</small></td><td>{farm.assigned_plan_name || farm.assigned_plan_code || "No plan"}<small>{farm.assignment_status === "assigned" ? (farm.assigned_plan_active ? "Plan available" : "Plan inactive or missing") : "Unassigned"}</small></td><td><strong>{farm.subscription_status === "legacy" ? "Legacy / no expiry" : farm.subscription_status === "grace" ? "Grace period" : farm.subscription_status === "expired" ? "Expired" : "Active"}</strong><small>{farm.subscription_expires_at ? `Expires ${new Date(farm.subscription_expires_at).toLocaleDateString()}` : "No expiry recorded"}</small><small>{farm.subscription_grace_ends_at ? `Grace ends ${new Date(farm.subscription_grace_ends_at).toLocaleDateString()}` : ""}</small></td><td>{count(farm.payments_count)}<small>{count(farm.pending_payments_count)} pending · {count(farm.failed_payments_count)} failed</small></td><td>{kes(farm.paid_amount_kes)}</td><td>{farm.latest_payment ? <><strong>{kes(farm.latest_payment.amount)} {farm.latest_payment.currency}</strong><small>{farm.latest_payment.status} · {farm.latest_payment.created_at ? new Date(farm.latest_payment.created_at).toLocaleDateString() : "Date unavailable"}</small>{farm.latest_payment.duration_days != null && <small>Purchased term: {farm.latest_payment.duration_days} days · grace: {farm.latest_payment.grace_period_days ?? 0} days</small>}{farm.latest_payment.id && <small>Payment ID: {farm.latest_payment.id}</small>}{farm.latest_payment.phone && <small>Phone: {farm.latest_payment.phone}</small>}{farm.latest_payment.checkout_request_id && <small>Checkout: {farm.latest_payment.checkout_request_id}</small>}{farm.latest_payment.merchant_request_id && <small>Merchant: {farm.latest_payment.merchant_request_id}</small>}{farm.latest_payment.mpesa_receipt && <small>Receipt: {farm.latest_payment.mpesa_receipt}</small>}{farm.latest_payment.result_description && <small>{farm.latest_payment.result_description}</small>}</> : "No payment record"}</td></tr>)}
        </tbody></table></div> : <p className="global-admin-empty">No farms have been registered yet.</p>}
      </section>
      {error && <p className="global-admin-inline-error" role="status">{error}</p>}
      <p className="global-admin-updated">Last updated: {data.generated_at ? new Date(data.generated_at).toLocaleString() : "Not available"}</p>
    </section>
  );
}
