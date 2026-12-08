import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./global-farm-management.css";

const number = (value) => new Intl.NumberFormat().format(Number(value || 0));

export function GlobalFarmManagement() {
  const [farms, setFarms] = useState([]);
  const [meta, setMeta] = useState({ current_page: 1, last_page: 1, total: 0 });
  const [search, setSearch] = useState("");
  const [accountType, setAccountType] = useState("");
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const loadFarms = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await api.get("/crm/admin/farm-directory", {
        params: { search: search.trim() || undefined, account_type: accountType || undefined, page, per_page: 20 },
      });
      setFarms(response.data?.data || []);
      setMeta(response.data?.meta || { current_page: 1, last_page: 1, total: 0 });
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load the farm directory.");
    } finally {
      setLoading(false);
    }
  }, [search, accountType, page]);

  useEffect(() => {
    const timer = window.setTimeout(loadFarms, 250);
    return () => window.clearTimeout(timer);
  }, [loadFarms]);

  const changeSearch = (value) => { setSearch(value); setPage(1); };
  const changeType = (value) => { setAccountType(value); setPage(1); };

  return (
    <section className="global-farm-management" aria-labelledby="global-farm-title" aria-busy={loading}>
      <div className="global-farm-heading">
        <div><span className="eyebrow">Agricore · Global administration</span><h1 id="global-farm-title">Farm management</h1><p>Search registered farms and review ownership, registration details and platform activity.</p></div>
        <div className="global-farm-total"><strong>{number(meta.total)}</strong><span>farms found</span></div>
      </div>

      <div className="global-farm-filters panel-card">
        <label className="global-farm-search"><span>Search farms</span><input type="search" aria-label="Search farms by farm, owner, email or location" value={search} onChange={(event) => changeSearch(event.target.value)} placeholder="Farm, owner, email or location" /></label>
        <label><span>Account type</span><select aria-label="Filter farms by account type" value={accountType} onChange={(event) => changeType(event.target.value)}><option value="">All account types</option><option value="individual">Individual</option><option value="corporate">Corporate</option></select></label>
        <button className="secondary-button" type="button" onClick={loadFarms} disabled={loading}>{loading ? "Refreshing…" : "Refresh"}</button>
      </div>

      {error && <div className="global-farm-error" role="alert">{error}<button type="button" onClick={loadFarms}>Retry</button></div>}
      {loading && farms.length === 0 ? <div className="panel-card global-farm-empty" role="status" aria-live="polite">Loading registered farms…</div> : error && farms.length === 0 ? null : farms.length === 0 ? <div className="panel-card global-farm-empty"><h2>No farms found</h2><p>Try another search term or clear the account-type filter.</p></div> : (
        <div className="global-farm-list">
          {farms.map((farm) => <article className="panel-card global-farm-card" key={farm.id}>
            <div className="global-farm-card-top">
              <div><span className="global-farm-type">{farm.account_type || "Account type not specified"}</span><h2>{farm.name}</h2><p>{farm.location || "Location not provided"}{farm.organization_name ? ` · ${farm.organization_name}` : ""}</p></div>
              <span className="global-farm-plan">{farm.subscription_plan || "No plan assigned"}</span>
            </div>
            <div className="global-farm-owner"><span className="eyebrow">Farm owner</span><strong>{farm.owner?.name || "Owner not linked"}</strong><span>{farm.owner?.email || "No owner email"}</span>{farm.owner?.phone && <span>{farm.owner.phone}</span>}</div>
            <div className="global-farm-activity">
              <div><strong>{number(farm.activity?.members)}</strong><span>Members</span></div>
              <div><strong>{number(farm.activity?.animals)}</strong><span>Animals</span></div>
              <div><strong>{number(farm.activity?.crop_plots)}</strong><span>Crop plots</span></div>
              <div><strong>{number(farm.activity?.orders)}</strong><span>Orders</span></div>
            </div>
            <div className="global-farm-meta"><span>Activities: {(farm.production_types || []).join(", ") || farm.farming_type || "Not recorded"}</span><span>Registered: {farm.registered_at ? new Date(farm.registered_at).toLocaleDateString() : "Not available"}</span></div>
          </article>)}
        </div>
      )}
      <nav className="global-farm-pagination" aria-label="Farm directory pagination"><span aria-live="polite">Page {meta.current_page || 1} of {meta.last_page || 1}</span><div><button className="secondary-button" type="button" disabled={loading || page <= 1} onClick={() => setPage((current) => Math.max(1, current - 1))}>Previous</button><button className="secondary-button" type="button" disabled={loading || page >= (meta.last_page || 1)} onClick={() => setPage((current) => current + 1)}>Next</button></div></nav>
    </section>
  );
}
