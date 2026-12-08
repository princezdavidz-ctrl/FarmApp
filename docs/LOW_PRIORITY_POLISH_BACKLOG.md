# Agricore low-priority polish backlog

This backlog contains non-blocking improvements that can be handled after core workflows, security controls, and production reliability are stable. These items must not delay registration, authentication, data integrity, payment safety, or account-access enforcement.

## 1. Interface consistency

- [ ] Review typography, spacing, button sizes, and icon usage across Main, Buyer, Supplier, Veterinary, Driver, and CRM.
- [ ] Standardise loading, empty, success, and recoverable-error states.
- [ ] Ensure destructive actions use clear confirmation language.
- [ ] Check that labels and navigation names are consistent across applications.

## 2. Accessibility and usability

- [ ] Check text contrast and readable font sizes.
- [ ] Check keyboard navigation and visible focus states in CRM.
- [ ] Add meaningful labels to icon-only controls.
- [ ] Review touch-target sizes on mobile.
- [ ] Check layouts at narrow phone, tablet, and desktop widths.

## 3. Help and onboarding content

- [ ] Add concise in-app explanations for non-obvious farm terminology.
- [ ] Add contextual help for subscription features and account settings.
- [ ] Prepare short user guides for farmers, buyers, suppliers, veterinarians, and drivers.
- [ ] Add a CRM administrator quick-start guide.

## 4. Demo and support readiness

- [ ] Prepare clearly labelled demo data for screenshots and demonstrations.
- [ ] Create a support triage template for user-reported issues.
- [ ] Document common troubleshooting steps for login, OTP, and connectivity.
- [ ] Prepare release notes for each application.

## 5. Completion criteria

- [ ] Each polish item is reviewed on the relevant app and screen sizes.
- [ ] No core workflow or API behaviour is changed without a separate implementation task.
- [ ] Accessibility findings are recorded with severity and remediation.
- [ ] Documentation is reviewed before public launch.

## Explicitly out of scope for this backlog

The following are higher-priority release gates and must be tracked separately:

- Registration and OTP reliability.
- Authentication and cross-app farm account enforcement.
- Database integrity, backups, and migration safety.
- Payment processing, callbacks, and reconciliation.
- Production deployment approval and rollback readiness.
