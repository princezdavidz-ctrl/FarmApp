import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./global-farm-management.css";

const number = (value) => new Intl.NumberFormat().format(Number(value || 0));

function FarmAdminControls({ farm, onUpdated }) {
  const [verificationStatus, setVerificationStatus] = useState(farm.verification_status || "pending");
  const [verificationNote, setVerificationNote] = useState(farm.verification_note || "");
  const [accountStatus, setAccountStatus] = useState(farm.account_status || "active");
  const [accountReason, setAccountReason] = useState(farm.account_status_reason || "");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [auditOpen, setAuditOpen] = useState(false);
  const [auditLogs, setAuditLogs] = useState([]);
  const [auditLoading, setAuditLoading] = useState(false);

  useEffect(() => {
    setVerificationStatus(farm.verification_status || "pending");
    setVerificationNote(farm.verification_note || "");
    setAccountStatus(farm.account_status || "active");
    setAccountReason(farm.account_status_reason || "");
    setError("");
  }, [farm.id, farm.verification_status, farm.verification_note, farm.account_status, farm.account_status_reason]);

  const loadAudit = async () => {
    setError("");
    setAuditLoading(true);
    try {
      const response = await api.get(`/crm/admin/farms/${farm.id}/audit-logs`);
      setAuditLogs(response.data?.data || []);
      setAuditOpen(true);
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load farm audit history.");
    } finally { setAuditLoading(false); }
  };

  const saveVerification = async () => {
    if (verificationStatus === "rejected" && !verificationNote.trim()) {
      setError("A review note is required when rejecting verification.");
      return;
    }
    setSaving(true); setError("");
    try {
      await api.patch(`/crm/admin/farms/${farm.id}/verification`, {
        status: verificationStatus, note: verificationNote.trim() || null,
      });
      onUpdated();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to update verification.");
    } finally { setSaving(false); }
  };

  const saveAccountStatus = async () => {
    if (accountStatus !== "active" && !accountReason.trim()) {
      setError("A reason is required for suspension or restriction.");
      return;
    }

    const currentStatus = farm.account_status || "active";
    const action = accountStatus === "active" && currentStatus !== "active"
      ? "reinstate"
      : accountStatus === "suspended"
        ? "suspend"
        : accountStatus === "restricted"
          ? "restrict"
          : "change";
    const confirmation = action === "reinstate"
      ? "Reinstate this farm? Its normal access will be restored."
      : action === "suspend"
        ? "Suspend this farm? Normal farm operations will be blocked."
        : action === "restrict"
          ? "Restrict this farm? It will retain read-only access and billing/support recovery."
          : "Save this account-status change?";
    if (!window.confirm(confirmation)) return;

    setSaving(true); setError("");
    try {
      await api.patch(`/crm/admin/farms/${farm.id}/account-status`, {
        status: accountStatus, reason: accountReason.trim() || null,
      });
      if (accountStatus === "active") setAccountReason("");
      await onUpdated();
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to update account status.");
    } finally { setSaving(false); }
  };

  return <div className="global-farm-controls">
    <div className="global-farm-control-row">
      <label><span>Verification</span><select value={verificationStatus} onChange={(event) => setVerificationStatus(event.target.value)} disabled={saving}>
        <option value="pending">Pending</option><option value="verified">Verified</option><option value="rejected">Rejected</option>
      </select></label>
      <label className="global-farm-control-note"><span>Review note {verificationStatus === "rejected" ? "(required)" : "(optional)"}</span><input value={verificationNote} onChange={(event) => setVerificationNote(event.target.value)} maxLength={1000} placeholder="Reason or review details" disabled={saving}/></label>
      <button className="secondary-button" type="button" disabled={saving || verificationStatus === (farm.verification_status || "pending") && verificationNote === (farm.verification_note || "")} onClick={saveVerification}>Save review</button>
    </div>
    <div className="global-farm-control-row">
      <label><span>Account access</span><select value={accountStatus} onChange={(event) => setAccountStatus(event.target.value)} disabled={saving}>
        <option value="active">Active</option><option value="restricted">Restricted</option><option value="suspended">Suspended</option>
      </select></label>
      <label className="global-farm-control-note"><span>Reason {accountStatus !== "active" ? "(required)" : "(optional)"}</span><input value={accountReason} onChange={(event) => setAccountReason(event.target.value)} maxLength={1000} placeholder="Explain the account status change" disabled={saving}/></label>
      <button className="secondary-button" type="button" disabled={saving || accountStatus === (farm.account_status || "active") && accountReason === (farm.account_status_reason || "")} onClick={saveAccountStatus}>{accountStatus === "active" && (farm.account_status || "active") !== "active" ? "Reinstate farm" : accountStatus === "suspended" ? "Suspend farm" : accountStatus === "restricted" ? "Restrict access" : "Save access"}</button>
    </div>
    {error && <p className="global-farm-control-error" role="alert">{error}</p>}
    <div className="global-farm-audit-header"><span className="global-farm-audit-hint">Administrative changes are recorded in the farm audit history.</span><button className="text-button" type="button" onClick={auditOpen ? () => setAuditOpen(false) : loadAudit} disabled={auditLoading}>{auditLoading ? "Loading history…" : auditOpen ? "Hide audit history" : "View audit history"}</button></div>
    {auditOpen && <div className="global-farm-audit-list">{auditLogs.length === 0 ? <span>No administrative actions recorded yet.</span> : auditLogs.map((log) => <div className="global-farm-audit-entry" key={log.id}><strong>{log.action}</strong><span>{log.actor} · {log.created_at ? new Date(log.created_at).toLocaleString() : "Date unavailable"}</span><small>{(log.metadata?.from || "") + (log.metadata?.to ? " → " + log.metadata.to : "")}{log.metadata?.reason || log.metadata?.note ? " · " + (log.metadata.reason || log.metadata.note) : ""}</small></div>)}</div>}
  </div>;
}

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
    <section className="global-farm-management">
      <div className="global-farm-heading">
        <div><span className="eyebrow">Agricore · Global administration</span><h1>Farm management</h1><p>Search registered farms and review ownership, registration details and platform activity.</p></div>
        <div className="global-farm-total"><strong>{number(meta.total)}</strong><span>farms found</span></div>
      </div>

      <div className="global-farm-filters panel-card">
        <label className="global-farm-search"><span>Search farms</span><input value={search} onChange={(event) => changeSearch(event.target.value)} placeholder="Farm, owner, email or location" /></label>
        <label><span>Account type</span><select value={accountType} onChange={(event) => changeType(event.target.value)}><option value="">All account types</option><option value="individual">Individual</option><option value="corporate">Corporate</option></select></label>
        <button className="secondary-button" type="button" onClick={loadFarms} disabled={loading}>{loading ? "Refreshing…" : "Refresh"}</button>
      </div>

      {error && <div className="global-farm-error" role="alert">{error}<button type="button" onClick={loadFarms}>Retry</button></div>}
      {loading && farms.length === 0 ? <div className="panel-card global-farm-empty">Loading registered farms…</div> : farms.length === 0 ? <div className="panel-card global-farm-empty"><h2>No farms found</h2><p>Try another search term or clear the account-type filter.</p></div> : (
        <div className="global-farm-list">
          {farms.map((farm) => <article className="panel-card global-farm-card" key={farm.id}>
            <div className="global-farm-card-top">
              <div><span className="global-farm-type">{farm.account_type || "Account type not specified"}</span><h2>{farm.name}</h2><p>{farm.location || "Location not provided"}{farm.organization_name ? ` · ${farm.organization_name}` : ""}</p></div>
              <div className="global-farm-status-pills"><span className={`global-farm-status-pill verification-${farm.verification_status || "pending"}`}>Verification: {farm.verification_status || "pending"}</span><span className={`global-farm-status-pill account-${farm.account_status || "active"}`}>Account: {farm.account_status || "active"}</span><span className="global-farm-plan">{farm.subscription_plan || "No plan assigned"}</span></div>
            </div>
            <div className="global-farm-owner"><span className="eyebrow">Farm owner</span><strong>{farm.owner?.name || "Owner not linked"}</strong><span>{farm.owner?.email || "No owner email"}</span>{farm.owner?.phone && <span>{farm.owner.phone}</span>}</div>
            <div className="global-farm-activity">
              <div><strong>{number(farm.activity?.members)}</strong><span>Members</span></div>
              <div><strong>{number(farm.activity?.animals)}</strong><span>Animals</span></div>
              <div><strong>{number(farm.activity?.crop_plots)}</strong><span>Crop plots</span></div>
              <div><strong>{number(farm.activity?.orders)}</strong><span>Orders</span></div>
            </div>
            <div className="global-farm-meta"><span>Activities: {(farm.production_types || []).join(", ") || farm.farming_type || "Not recorded"}</span><span>Registered: {farm.registered_at ? new Date(farm.registered_at).toLocaleDateString() : "Not available"}</span></div>
            <FarmAdminControls farm={farm} onUpdated={loadFarms} />
          </article>)}
        </div>
      )}
      <div className="global-farm-pagination"><span>Page {meta.current_page || 1} of {meta.last_page || 1}</span><div><button className="secondary-button" type="button" disabled={loading || page <= 1} onClick={() => setPage((current) => Math.max(1, current - 1))}>Previous</button><button className="secondary-button" type="button" disabled={loading || page >= (meta.last_page || 1)} onClick={() => setPage((current) => current + 1)}>Next</button></div></div>
    </section>
  );
}
