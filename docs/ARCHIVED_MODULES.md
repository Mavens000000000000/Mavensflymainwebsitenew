# Archived modules

## Procurement Desk (archived 2026-12-14)

Replaced on every menu by **Website Leads**. Nothing was deleted.

Still in place:
- Screens: `lib/features/admin/admin_hotel_desk.dart`, `lib/features/procurement/*`, Vendor WA Templates.
- Data: `hotelRequests`, `hotelRequestStatus`, `hotelVendors`, `requestFanout` and their subcollections.
- Rules: the `procurement.*` permissions and every `hotelRequests` rule.
- Server: the vendor distribution pipeline (`functions/request-fanout.js`), still governed by its own
  switches in `settings` (`pipelineEnabled`, `autoFanout`).

Hidden: the Procurement Desk and Vendor WA Templates menu items, the Operations rail entry, the dashboard's
Procurement Pulse card and attention row.

To bring it back: set `kProcurementDeskArchived = false` in
`lib/features/admin/widgets/admin_nav_config.dart` and add `'Procurement Desk'` back to the SUPPLIERS group
of `kOperationsRail` in `lib/features/admin/admin_dashboard.dart`.

A website request saved to `hotelRequests` now also becomes a lead in `inquiries` (id `req_<request id>`),
written by `functions/lead-ownership.js`.
