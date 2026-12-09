import { useCallback, useEffect, useState } from "react";
import { api } from "../api";
import "./veterinary-reporting-workspace.css";

const money = (value) => new Intl.NumberFormat("en-KE", { style: "currency", currency: "KES" }).format(Number(value || 0));
const dateTime = (value) => value ? new Date(value).toLocaleString() : "—";
const label = (value) => String(value || "unknown").replaceAll("_", " ");

const initialFilters = {
  search: "",
  county: "",
  provider_status: "all",
  subscription: "all",
  appointment_status: "all",
  from: "",
  to: "",
};

export function VeterinaryReportingWorkspace() {
  const [filters, setFilters] = useState(initialFilters);
  const [appliedFilters, setAppliedFilters] = useState(initialFilters);
  const [report, setReport] = useState(null);
  const [providerPage, setProviderPage] = useState(1);
  const [appointmentPage, setAppointmentPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const params = Object.fromEntries(
        Object.entries(appliedFilters).filter(([, value]) => value !== "" && value !== "all"),
      );
      const response = await api.get("/crm/admin/veterinary-reporting", { params: { ...params, per_page: 50, provider_page: providerPage, appointment_page: appointmentPage } });
      setReport(response.data?.data || null);
    } catch (requestError) {
      setError(requestError.response?.data?.message || "Unable to load veterinary reporting.");
    } finally {
      setLoading(false);
    }
  }, [appliedFilters, providerPage, appointmentPage]);

  useEffect(() => { load(); }, [load]);

  const update = (field, value) => setFilters((current) => ({ ...current, [field]: value }));
  const summary = report?.summary || {};

  return (
    <section className="veterinary-reporting-workspace">
      <header className="vet-report-heading">
        <div>
          <div className="eyebrow">Agricore central administration</div>
          <h2>Veterinary reporting</h2>
          <p>Monitor provider approvals, subscription coverage, service catalogues and farm appointments.</p>
        </div>
        <button className="ghost-button" type="button" onClick={load} disabled={loading}>↻ Refresh</button>
      </header>

      {error && <div className="vet-report-alert" role="alert">{error}</div>}

      <div className="vet-report-metrics" aria-live="polite">
        <article><span>Veterinary providers</span><strong>{summary.providers_total ?? "—"}</strong><small>{summary.providers_approved ?? 0} approved · {summary.providers_pending ?? 0} pending</small></article>
        <article><span>Active subscriptions</span><strong>{summary.subscriptions_active ?? "—"}</strong><small>{summary.subscriptions_expired ?? 0} expired</small></article>
        <article><span>Appointments</span><strong>{summary.appointments_total ?? "—"}</strong><small>{summary.appointments_pending ?? 0} pending · {summary.appointments_confirmed ?? 0} confirmed</small></article>
        <article><span>Completed consultations</span><strong>{summary.appointments_completed ?? "—"}</strong><small>{summary.appointments_declined ?? 0} declined · {summary.appointments_cancelled ?? 0} cancelled</small></article>
        <article><span>Subscription revenue</span><strong>{money(summary.subscription_revenue_kes)}</strong><small>Verified paid veterinary subscriptions</small></article>
      </div>

      <form className="vet-report-filters" onSubmit={(event) => { event.preventDefault(); setProviderPage(1); setAppointmentPage(1); setAppliedFilters(filters); }}>
        <label className="vet-report-search">Search provider, clinic, farm or requester<input value={filters.search} onChange={(event) => update("search", event.target.value)} placeholder="Name, clinic, phone or farm" /></label>
        <label>County<select value={filters.county} onChange={(event) => update("county", event.target.value)}><option value="">All counties</option>{(report?.counties || []).map((county) => <option key={county} value={county}>{county}</option>)}</select></label>
        <label>Provider approval<select value={filters.provider_status} onChange={(event) => update("provider_status", event.target.value)}><option value="all">All statuses</option><option value="pending">Pending</option><option value="approved">Approved</option><option value="rejected">Rejected</option></select></label>
        <label>Subscription<select value={filters.subscription} onChange={(event) => update("subscription", event.target.value)}><option value="all">All subscriptions</option><option value="active">Active</option><option value="expired">Expired</option><option value="unpaid">Unpaid / not started</option></select></label>
        <label>Appointment status<select value={filters.appointment_status} onChange={(event) => update("appointment_status", event.target.value)}><option value="all">All appointments</option><option value="pending">Pending</option><option value="confirmed">Confirmed</option><option value="completed">Completed</option><option value="declined">Declined</option><option value="cancelled">Cancelled</option></select></label>
        <label>Scheduled from<input type="date" value={filters.from} onChange={(event) => update("from", event.target.value)} /></label>
        <label>Scheduled to<input type="date" value={filters.to} onChange={(event) => update("to", event.target.value)} min={filters.from || undefined} /></label>
        <div className="vet-report-filter-actions"><button className="primary-button" type="submit">Apply filters</button><button className="ghost-button" type="button" onClick={() => { setFilters(initialFilters); setProviderPage(1); setAppointmentPage(1); setAppliedFilters(initialFilters); }}>Clear</button></div>
      </form>

      <section className="vet-report-panel">
        <div className="vet-report-panel-heading"><div><h3>Provider directory</h3><p>Approval, licence, subscription and service-catalogue visibility.</p></div><span>{report?.providers_meta?.total ?? 0} providers</span></div>
        {loading && !report ? <p className="vet-report-empty">Loading veterinary providers…</p> : (report?.providers || []).length === 0 ? <p className="vet-report-empty">No providers match these filters.</p> : (
          <div className="vet-report-provider-list">
            {report.providers.map((provider) => (
              <article className="vet-report-provider" key={provider.id}>
                <div className="vet-report-provider-main">
                  <div><h4>{provider.name || "Veterinarian"} <span className={`vet-report-status ${provider.status}`}>{label(provider.status)}</span></h4><p>{provider.clinic_name || "Clinic not listed"} · {provider.county || "County unavailable"}</p><p>{provider.email || "No email"} · {provider.phone || "No phone"}</p><small>Licence: {provider.license_number || "Not recorded"} · {provider.specialization || "General practice"}</small></div>
                  <div className="vet-report-provider-stats"><strong>{provider.completed_appointments_count}/{provider.appointments_count}</strong><span>completed / total</span><strong>{provider.subscription_active ? "Active" : "Inactive"}</strong><span>subscription · expires {provider.subscription_expires_at ? new Date(provider.subscription_expires_at).toLocaleDateString() : "not set"}</span><strong>{money(provider.subscription_revenue_kes)}</strong><span>paid subscription value</span></div>
                </div>
                <div className="vet-report-services"><strong>Services ({provider.services_count})</strong>{provider.services?.length ? provider.services.map((service, index) => <span key={`${provider.id}-${index}`} className={service.active ? "" : "inactive"}>{service.name} · {money(service.price)} · {service.duration_minutes} min{service.active ? "" : " · inactive"}</span>) : <span>No services configured</span>}</div>
              </article>
            ))}
          </div>
        )}
        {(report?.providers_meta?.last_page || 1) > 1 && <div className="vet-report-pagination"><button className="ghost-button" type="button" disabled={providerPage <= 1 || loading} onClick={() => setProviderPage((page) => page - 1)}>Previous providers</button><span>Page {report.providers_meta.current_page} of {report.providers_meta.last_page}</span><button className="ghost-button" type="button" disabled={providerPage >= report.providers_meta.last_page || loading} onClick={() => setProviderPage((page) => page + 1)}>Next providers</button></div>}
      </section>

      <section className="vet-report-panel">
        <div className="vet-report-panel-heading"><div><h3>Appointment activity</h3><p>Operational visibility for booking and completion trends. Clinical notes are not displayed here.</p></div><span>{report?.appointments_meta?.total ?? 0} records</span></div>
        {loading && !report ? <p className="vet-report-empty">Loading appointment activity…</p> : (report?.appointments || []).length === 0 ? <p className="vet-report-empty">No appointments match these filters.</p> : (
          <div className="vet-report-table-wrap">
            <table className="vet-report-table">
              <thead><tr><th>Appointment</th><th>Farm / requester</th><th>Veterinarian</th><th>Service</th><th>Scheduled</th><th>Status</th><th>Health record</th></tr></thead>
              <tbody>{report.appointments.map((appointment) => <tr key={appointment.id}>
                <td>#{appointment.id}<small>{appointment.animal_name || appointment.animal_type}</small></td>
                <td>{appointment.farm_name || "Farm"}<small>{appointment.requester_name || "Requester"} · {appointment.requester_phone || "No phone"}</small></td>
                <td>{appointment.veterinarian_name || "Veterinarian"}<small>{appointment.clinic_name || "Clinic"} · {appointment.county || "County"}</small></td>
                <td>{appointment.service_name || "Consultation"}<small>{appointment.service_price == null ? "Price unavailable" : money(appointment.service_price)}</small></td>
                <td>{dateTime(appointment.scheduled_at)}</td>
                <td><span className={`vet-report-status ${appointment.status}`}>{label(appointment.status)}</span></td>
                <td>{appointment.medical_record_id ? `Linked #${appointment.medical_record_id}` : "—"}</td>
              </tr>)}</tbody>
            </table>
          </div>
        )}
        {(report?.appointments_meta?.last_page || 1) > 1 && <div className="vet-report-pagination"><button className="ghost-button" type="button" disabled={appointmentPage <= 1 || loading} onClick={() => setAppointmentPage((page) => page - 1)}>Previous appointments</button><span>Page {report.appointments_meta.current_page} of {report.appointments_meta.last_page}</span><button className="ghost-button" type="button" disabled={appointmentPage >= report.appointments_meta.last_page || loading} onClick={() => setAppointmentPage((page) => page + 1)}>Next appointments</button></div>}
      </section>
      <p className="vet-report-footnote">Provider and subscription metrics are current snapshots; provider performance counts are lifetime totals. Date filters apply to the appointment summary and activity table, while search, county and appointment-status filters apply to the activity table. Subscription revenue includes paid KES veterinary subscription transactions only.</p>
    </section>
  );
}
