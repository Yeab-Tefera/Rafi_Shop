# Rafi Shop V1 — FINAL Codex Reference Package

## Read in this order

1. `FINAL_IMPLEMENTATION_RULES.md` — binding conflict resolution and final V1 operating rules.
2. `Rafi_Shop_SAD_v1.2_Final_Clarified_2026-12-21.docx` — primary business requirements for everything not explicitly overridden by item 1.
3. `Rafi_Shop_V1_Technical_Implementation_Specification_v1.1(1).pdf` — architecture and engineering guidance only where consistent with items 1–2.
4. `Rafi_Shop_Technical_Spec_v1.1_Clarified_Addendum.pdf` — retained for reference; it substantially duplicates the technical specification and is not an independent authority where it conflicts with item 1.
5. `Rafi_Shop_V3_Prototype_Clarified.html` — visual reference only. Its demo JavaScript, sample data and workflow labels are not production logic.
6. `CODEX_MASTER_INSTRUCTION.md` — implementation task and execution sequence.

## Authority

`FINAL_IMPLEMENTATION_RULES.md` resolves known contradictions and overrides conflicting supplier-management, order/payment-status, revised-price, refund-timing and prototype-coverage statements in older files. The SAD remains the business requirements authority for all other requirements. Do not reopen resolved decisions or invent new features.

The SAD's internal document control says Version 1.2 (Final); the filename has been corrected to match that existing content. The former filename incorrectly said v1.0.

## Important V1 boundaries

- No in-app supplier directory, supplier-product links, supplier availability tracking, supplier allocations or procurement workflow. Rafi sources manually outside the app.
- Optional own-stock tracking only for goods physically held by Rafi.
- CBE/Telebirr payments are manually verified. Evidence submission is not verification.
- Order status and payment status are independent.
- Revised terms require explicit customer acceptance before confirmation.
- The one-hour customer refund window uses actual deposit transaction time; Rafi rejection after a paid deposit requires a full refund regardless of that window.
- Push notifications are required; promotional opt-out does not disable essential order notifications.
- Categories can be created, edited, reordered, shown and hidden; hiding preserves historical references.

Use `CODEX_MASTER_INSTRUCTION.md` as the task prompt. Inspect `AGENTS.md`, `README.md`, repository structure and existing implementation before changing code. Do not create a second project or rewrite working components without a demonstrated reason.
