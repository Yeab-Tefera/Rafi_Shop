# RAFI SHOP V1 — FINAL IMPLEMENTATION RULES & CONFLICT RESOLUTION

**Status:** Binding implementation clarification, 21 December 2026  
**Purpose:** Resolve contradictions between the SAD, Technical Implementation Specification v1.1, its duplicated/clarified copy, and the HTML prototype. This is a build instruction, not a new feature specification.

## 1. Document authority

Use this precedence when implementing:

1. **This file (`FINAL_IMPLEMENTATION_RULES.md`)** for the specific conflicts and decisions listed below.
2. **`Rafi_Shop_SAD_v1.2_Final_Clarified_2026-12-21.docx`** for all other business requirements. The document's internal cover correctly identifies it as SAD v1.2 Final; the former filename incorrectly said v1.0 and has been corrected.
3. **Technical Implementation Specification v1.1** for architecture/security/engineering guidance only where it does not conflict with items 1–2.
4. **HTML prototype** for visual styling and layout inspiration only. It is not a functional specification and its demo data, labels, buttons, statuses and JavaScript are not authoritative.

The file named `Rafi_Shop_Technical_Spec_v1.1_Clarified_Addendum.pdf` is a duplicate/near-duplicate of the Technical Implementation Specification v1.1, not a reliable independent override. Do not treat its filename as proof that every conflict was resolved.

## 2. Supplier sourcing — simplify V1

The earlier technical specification incorrectly expands supplier handling into an in-app supplier directory, product-to-supplier records, supplier availability notes, supplier allocations and split sourcing.

**Do not implement those features in V1.** Rafi checks availability and contacts suppliers outside the app. The app must not require supplier records, supplier logins, supplier-product links, supplier availability/quantity tracking, supplier selection, supplier allocations, purchase orders, goods receipts, supplier invoices, supplier payment ledgers or procurement workflows.

The admin may record a simple internal note or estimated/actual source cost against an order item only if needed for the SAD's cost/margin reporting. This must not become supplier management or procurement software. Customer-facing screens must never expose internal costs or sourcing notes.

Optional own-stock tracking is only for units physically held by Rafi. It is not mandatory for supplier-sourced items. If own-stock tracking is enabled, reserve quantities transactionally on order confirmation and release/consume each reservation exactly once.

## 3. Order status and payment status are separate

Never place payment labels inside the order-status field or use one status to represent both concepts.

**Order status values:**
- Pending
- Confirmed
- Out for Delivery
- Completed
- Failed Delivery
- Rejected
- Cancelled

Preserve Failed Delivery as its own state. It is not synonymous with Cancelled or Rejected. Do not invent an automatic transition from Failed Delivery to Cancelled or an automatic refund outcome.

**Payment status is a separate field/workflow.** It must represent whether a deposit is not required, awaiting payment, submitted for manual verification, verified, not found/rejected, or refunded. Use clear UI labels; do not show “Awaiting payment” as an order status.

A customer can submit an order before paying the deposit. That order remains Pending while its payment status is Awaiting Payment. A submitted screenshot/reference is not proof of payment. Rafi manually checks the receiving CBE/Telebirr account and records the verification.

## 4. Revised price / terms

If Rafi changes the price, quantity, availability, delivery arrangement or other material order terms after submission:

1. Preserve the original submitted terms and total.
2. Save a versioned proposed revision, the reason and the admin actor/time.
3. Notify the customer and present the revised terms clearly.
4. The customer must explicitly accept the current revision before the order can be Confirmed.
5. If the customer declines, do not confirm the revised order. Rafi may follow the existing rejection/cancellation process and record the outcome.
6. Acceptance of an old/stale revision must not accept a newer revision.

A revision-pending order remains Pending; use a separate revision/approval flag or revision status rather than inventing a new order status. Do not silently replace the original order total.

## 5. Deposit, payment timestamp and refund rules

- Keep order status, payment status and refund status independent.
- Store payment evidence submission time separately from the actual payment transaction time and the later manual verification time.
- The one-hour customer cancellation/refund window is anchored to the **actual deposit transaction time**, confirmed by Rafi during manual verification. It does not start when the customer uploads a screenshot/reference, submits an order, or when Rafi later verifies it.
- Persist an explicit `deposit_paid_at` (or equivalent) transaction timestamp and a separate `verified_at` timestamp. Do not substitute one for the other. If the actual transaction time cannot be established, do not fabricate it; flag it for manual resolution.
- Within one hour after the deposit transaction, the customer may cancel and request the applicable refund. After the hour, the customer may still cancel where allowed, but the normal customer refund request is no longer offered. Rafi may still decide to refund as permitted by the SAD.
- **If Rafi rejects an order after a deposit was paid, the deposit is refunded in full regardless of the one-hour window** (SAD decision Q7). This is separate from the customer's time-limited cancellation refund.
- A refund is not complete merely because it is approved or created. Mark it Paid only after Rafi has actually sent it and records the destination/reference, amount, actor and time. V1 refunds are manual; no automatic refund transfer.
- **Failed Delivery refund/retention outcome remains a manual policy decision** where the SAD does not specify a definitive rule. Record the decision and reason; do not automate an assumed outcome.

## 6. Categories

Admin can create, edit/rename, reorder, show and hide categories. Hiding a category removes it from customer-facing discovery without deleting historical product/order references. Do not add permanent category deletion unless a later approved requirement explicitly requests it. Prevent hiding/deleting a category from silently orphaning products.

## 7. Notifications

Push notifications are a required V1 feature, not a placeholder. Implement the SAD-required order-status notifications, refund/payment-related notifications where specified, promotional broadcasts, customer promotional opt-out, notification inbox and relevant notification deep links. Order/status notifications must not be disabled by the promotional opt-out. Follow the SAD's daily promotional limit and quiet hours. Database state remains authoritative if push delivery fails.

## 8. Prototype correction guidance

The supplied HTML is a visual prototype, not a working application. Its demo JavaScript includes duplicate/legacy demo handlers and sample states. Do not copy its demo business logic into production.

When implementing or updating screens:
- Show Order Status and Payment Status as separate fields/columns/badges.
- Include all seven order states listed in Section 3, including Failed Delivery, Rejected and Cancelled.
- Show the revised-price review with explicit Accept and Decline actions and the current revision amount.
- Include category create/edit/reorder/show-hide controls in Admin.
- Include notification inbox/settings and admin broadcast controls required by the SAD.
- Keep the official embedded logo and approved ruby/black/ivory/gold/warm-neutral brand direction. Do not introduce a green commerce theme.

## 9. V1 scope guard

Do not add supplier management, automatic payment verification, shop-phone SMS reading, automatic refunds, driver app/live driver tracking, laptop admin dashboard, complex route optimization, multi-admin role management or full warehouse/procurement features. These are outside the agreed V1 scope unless the SAD explicitly includes a requirement; where the old technical PDF conflicts, this clarification wins.

Do not add new workflows merely because the prototype contains a button or the technical PDF proposes a candidate entity. Build the simplest implementation that satisfies the approved requirements.

## 10. Required acceptance checks

Before declaring the relevant work complete, verify:

1. An order can be Pending while payment is Awaiting Payment.
2. Payment submission does not mark payment Verified.
3. Order status and payment status can change independently.
4. A revised price cannot be confirmed until the customer accepts the latest revision.
5. Original order terms remain auditable after a revision.
6. The one-hour refund timer uses actual `deposit_paid_at`, not evidence upload or `verified_at`.
7. Rafi rejection after a paid deposit creates a full-refund obligation even after one hour.
8. Failed Delivery remains distinct and does not trigger an invented automatic refund.
9. Cancelled/rejected/failed outcomes do not erase payment/refund history.
10. Category hiding does not destroy historical records.
11. Promotional opt-out does not disable essential order-status notifications.
12. No supplier directory, supplier allocation or procurement tables/screens are required for V1.
13. Optional own-stock reservation/release is transactional and idempotent.
14. Customer access controls prevent access to another customer's order, payment evidence, private costs and admin notes.

---

**Codex instruction:** If an old PDF paragraph, table, entity list or acceptance test conflicts with this file, follow this file and record the superseded reference in the implementation notes. Do not stop to ask the user about conflicts already resolved here.
