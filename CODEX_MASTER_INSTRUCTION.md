# RAFI SHOP — V1 IMPLEMENTATION INSTRUCTION

You are the lead software engineer responsible for implementing Rafi Shop V1. This is an implementation project, not another redesign or planning exercise.

## Mandatory first reading and authority

Read `README_FOR_CODEX.md`, then `FINAL_IMPLEMENTATION_RULES.md`, then the SAD and technical references listed there.

Authority order:
1. `FINAL_IMPLEMENTATION_RULES.md` for all specifically resolved conflicts.
2. SAD v1.2 Final for all other business requirements.
3. Technical Specification v1.1 for compatible engineering guidance.
4. HTML prototype for visual reference only.

Do not reopen resolved conflicts. In particular, do not implement supplier directory/allocations/procurement; keep order and payment status separate; require customer acceptance of revised terms; use actual deposit transaction time for the one-hour refund window; and preserve Rafi's full-refund obligation when rejecting an order with a paid deposit.

## Main objective

Build a functional V1 in the existing repository, including the Android customer app, private Admin App, backend/database, catalogue, category management, authentication, cart/checkout, order management, manual payment verification, deposits/refunds, optional own-stock tracking, delivery/location, required push notifications, reporting and other approved SAD requirements.

## Non-negotiable development rules

1. Work in the existing repository. Inspect `AGENTS.md`, `README.md`, project structure, current code, migrations, backend, tests and build configuration before editing.
2. Preserve and reuse working code and architecture where reasonable. Do not rewrite from scratch without a demonstrated technical reason.
3. Do not add features not required by the SAD or final clarification. Do not introduce unnecessary frameworks, services, dependencies, abstractions or workflows.
4. Do not silently change business rules or redesign the approved brand direction.
5. Keep the customer experience simple and usable on ordinary Android phones.
6. No fake buttons, decorative controls presented as functional, or hardcoded demo data in production workflows.
7. Never expose admin credentials, private costs, internal notes, payment evidence or one customer's private data to another customer.
8. Make retryable operations safe against duplicate orders and repeated financial/stock actions.
9. Do not claim a feature works unless it has been tested.
10. Do not implement in-app supplier management or procurement. Rafi checks and contacts suppliers outside the app.

## Approved operating rules

- Rafi manually checks product availability and contacts suppliers outside the app. No supplier directory, supplier-product links, supplier availability tracking, supplier allocations or procurement workflow in V1.
- Own-stock tracking is optional and only for products physically held by Rafi.
- CBE/Telebirr payments are manually verified. A submitted screenshot or transaction reference is not verification.
- Order status and payment status are separate fields/workflows.
- A revised price or material term must be accepted by the customer before order confirmation. Preserve original terms and version revisions.
- The one-hour customer cancellation/refund window starts at actual deposit transaction time (`deposit_paid_at`), not evidence upload or manual verification time. Store verification time separately.
- If Rafi rejects an order after a deposit is paid, refund the deposit in full regardless of the one-hour window.
- Failed Delivery is a distinct order state; do not invent its refund outcome. Record a manual decision where the SAD leaves it open.
- Categories can be created, edited, reordered, shown and hidden. Hiding must preserve historical references.
- Push notifications are required. Promotional opt-out must not disable essential order-status notifications.
- Customer calls, attempts, outcomes and important agreements must be recorded in order history.
- Do not introduce automatic SMS payment verification or automatic refund transfers.

## Work sequence

### Stage 1 — Repository audit
Inspect the whole existing project and report:
- Current stack, app entry points and project structure.
- What is implemented, partially implemented, broken or missing against the SAD and final clarification.
- Database/schema/migration and backend status.
- Authentication and security status.
- Build/test status and concrete blockers.

Do not stop at a generic plan. After the audit, begin the first practical implementation stage unless a real blocker requires user input.

### Stage 2 — Foundation
Implement/correct database schema, migrations, authentication, access control, backend operations and security policies. Verify migrations run cleanly.

### Stage 3 — Customer application
Implement documented guest browsing, registration/login, catalogue/categories, search, product details, cart, checkout, order history, tracking, cancellation/refund request and notifications.

### Stage 4 — Admin application
Implement order handling, customer call records, product/category management, pricing helper, bulk pricing, optional own-stock management, payment verification, refunds, delivery/location, dashboard/reports and notification broadcasts.

### Stage 5 — Integration and testing
Connect both apps to the backend. Test complete customer-to-admin workflows, all order states, independent payment states, revised-price acceptance, payment verification, refund timing, stock behavior, access control, notification delivery and error/retry behavior. Use the acceptance checks in `FINAL_IMPLEMENTATION_RULES.md`.

Follow the technical specification's implementation sequence where compatible. Work in small, verifiable increments and run relevant tests after changes.

## Reporting after each stage
State briefly:
- What was implemented.
- Which SAD requirements are covered.
- Files/database components changed.
- Tests actually run and their results.
- Remaining work and blockers.

Do not ask questions already answered by the SAD or final clarification. Ask only when a genuine unresolved ambiguity blocks correct implementation.

## Final instruction
Build a working Rafi Shop V1 that follows the approved requirements. Do not expand scope or keep redesigning. Implement, test, fix and continue.
