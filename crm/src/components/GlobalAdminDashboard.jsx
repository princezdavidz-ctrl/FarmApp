import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./global-admin-dashboard.css";

const number = (value) => new Intl.NumberFormat().format(Number(value || 0));
const money = (value) => new Intl.NumberFormat("en-KE", {
  style: "currency",
  currency: "KES",
  maximumFractionDigits: 0,
}).format(Number(value || 0));

export function GlobalAdminDashboard({ onOpenSubscriptions, onOpenFarms }) {
  const [overview, setOverview] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const loadOverview = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await api.get("/crm/admin/overview");
      setOverview(response.data?.data || null);
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load the platform overview.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadOverview();
  }, [loadOverview]);

  if (loading && !overview) {
    return <section className="global-admin-state panel-card"><span className="eyebrow">Agricore platform</span><h2>Loading platform overview</h2><p>Collecting registered farm, user, marketplace and payment totals.</p></section>;
  }

  if (error && !overview) {
    return <section className="global-admin-state panel-card"><span className="eyebrow">Platform overview unavailable</span><h2>We could not load the global dashboard</h2><p>{error}</p><button className="primary-button" type="button" onClick={loadOverview}>Try again</button></section>;
  }

  if (!overview) return null;

  const metrics = [
    { label: "Registered farms", value: number(overview.farms?.total), detail: `${number(overview.farms?.individual)} individual · ${number(overview.farms?.corporate)} corporate` },
    { label: "Registered users", value: number(overview.users?.total), detail: `${number(overview.users?.new_last_30_days)} joined in the last 30 days` },
    { label: "Marketplace buyers", value: number(overview.marketplace?.buyers), detail: `${number(overview.marketplace?.orders)} total orders` },
    { label: "Revenue collected", value: money(overview.payments?.collected_kes), detail: `${number(overview.payments?.pending)} payments pending` },
  ];

  return (
    <section className="global-admin-dashboard" aria-labelledby="global-admin-title" aria-busy={loading}>
      <div className="global-admin-heading">
        <div><span className="eyebrow">Agricore · Platform administration</span><h1 id="global-admin-title">Super Admin Overview</h1><p>Monitor the entire Agricore ecosystem from one workspace.</p></div>
        <div className="global-admin-actions"><button className="secondary-button" type="button" onClick={onOpenFarms}>Manage farms</button><button className="secondary-button" type="button" onClick={onOpenSubscriptions}>Manage subscriptions</button><button className="primary-button" type="button" onClick={loadOverview} disabled={loading}>{loading ? "Refreshing..." : "Refresh overview"}</button></div>
      </div>

      <div className="global-admin-kpis" aria-label="Platform key metrics">
        {metrics.map((metric) => <article className="panel-card global-admin-kpi" key={metric.label}><span>{metric.label}</span><strong>{metric.value}</strong><small>{metric.detail}</small></article>)}
      </div>

      <div className="global-admin-grid">
        <section className="panel-card global-admin-panel">
          <div className="global-admin-panel-heading"><div><span className="eyebrow">Platform users</span><h2>Account distribution</h2></div></div>
          <div className="global-admin-role-list">
            <div><span>Farm owners</span><strong>{number(overview.users?.farm_owners)}</strong></div>
            <div><span>Farm managers</span><strong>{number(overview.users?.farm_managers)}</strong></div>
            <div><span>Farm workers</span><strong>{number(overview.users?.farm_workers)}</strong></div>
          </div>
        </section>
        <section className="panel-card global-admin-panel">
          <div className="global-admin-panel-heading"><div><span className="eyebrow">Marketplace activity</span><h2>Operations snapshot</h2></div></div>
          <div className="global-admin-role-list">
            <div><span>Total orders</span><strong>{number(overview.marketplace?.orders)}</strong></div>
            <div><span>Pending orders</span><strong>{number(overview.marketplace?.pending_orders)}</strong></div>
            <div><span>Failed payments</span><strong>{number(overview.payments?.failed)}</strong></div>
          </div>
        </section>
      </div>

      <section className="panel-card global-admin-panel global-admin-farms">
        <div className="global-admin-panel-heading"><div><span className="eyebrow">Latest registrations</span><h2>Recently registered farms</h2><p>Newest farms across all Agricore accounts.</p></div></div>
        {overview.farms?.recent?.length ? (
          <div className="global-admin-table-wrap" role="region" aria-label="Recently registered farms" tabIndex={0}><table className="global-admin-table"><caption className="visually-hidden">Recently registered farms across Agricore</caption><thead><tr><th scope="col">Farm</th><th scope="col">Owner</th><th scope="col">Location</th><th scope="col">Members</th><th scope="col">Account</th></tr></thead><tbody>
            {overview.farms.recent.map((farm) => <tr key={farm.id}><td><strong>{farm.name}</strong></td><td>{farm.owner?.name || "Owner not assigned"}<small>{farm.owner?.email || ""}</small></td><td>{farm.location || "Not provided"}</td><td>{number(farm.members_count)}</td><td>{farm.account_type || "Not specified"}</td></tr>)}
          </tbody></table></div>
        ) : <p className="global-admin-empty">No registered farms are available yet.</p>}
      </section>
      {error && <p className="global-admin-inline-error" role="alert">{error}</p>}
      <p className="global-admin-updated">Last updated: {overview.generated_at ? new Date(overview.generated_at).toLocaleString() : "Not available"}</p>
    </section>
  );
}
