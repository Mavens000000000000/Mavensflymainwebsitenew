# Notification architecture

> **Updated 22 August 2026.** The routing described below is now driven
> by a single EVENT CATALOGUE — `functions/notify-events.js`, mirrored
> for the console in `lib/data/models/notify_events.dart` and pinned
> between the two by `tool/rules/notifyevents.test.mjs`. Read this
> section first; the rest of the file still describes the delivery
> plumbing accurately.
>
> **One catalogue.** Every event has a stable id (`lead.new`,
> `booking.deadline`, `payment.received`…), an audience rule, a
> priority and the channels it may use. A screen names an event; it
> never chooses recipients, channels or loudness, because those are
> policy and policy belongs to the owner in one place.
>
> **Who decides.** The admin's matrix (Admin → Settings → Event &
> channel matrix, stored at `settings/notifications.events`) is an
> UPPER BOUND. Each member of staff's own preferences
> (`staff/{email}.notify.events`, editable behind the bell) are a
> filter INSIDE that bound: they may switch a channel off for
> themselves and may never switch on one the owner disabled. In-app is
> not removable by anybody — the notification centre is the record.
>
> **Loudness.** `urgent | high | normal | low`. Quiet hours
> (`quietFrom` / `quietTo`, Pakistan time — set from Procurement Desk →
> Settings → Vendor pipeline, stored on `settings/integrations`; a value on
> `settings/notifications` wins if both exist) hold
> everything except `urgent`. Two events carry that priority today, and
> both WhatsApp by default: `booking.deadline` (a ticketing or
> cancellation deadline about to pass) and `task.overdue`, which the
> fifteen-minute booking-alert sweep in `server/crons.js` raises once a
> day per booking while a task stays overdue. Both go through quiet
> hours.
>
> **The alarm budget is deliberate.** Fewer than ten events use
> WhatsApp by default and a test fails the build if that grows without
> somebody deciding it should. Between 80% and 99% of clinical monitor
> alarms are false or insignificant and the documented result is
> desensitisation; a travel desk's phone works the same way.
>
> **Retry.** A failed send stays in `notificationOutbox` with an
> attempt count and a backoff, and leaves after five attempts marked
> `failed`. A three-minute cron sweep (`sweepOutbox`) releases anything
> held for quiet hours or backed off — the change-listener cannot see
> those, because a held document changes no more.
>
> **Which events are LIVE today.** The catalogue defines 32; these are
> the ones something currently raises: `lead.new`, `lead.assigned`,
> `lead.status`, `lead.followup`, `lead.imported`, `request.new`,
> `vendor.quote`, `vendor.booking`, `invoice.created`,
> `payment.received`, `booking.confirmed`, `booking.assigned`,
> `booking.status`, `booking.cancelled`, `booking.voucher`,
> `booking.deadline`, `booking.approaching`, `booking.docs` and
> `task.overdue`. The rest are defined so a caller has a correct name
> to use when that workflow ships — they are not silently broken, they
> are simply not raised yet.
>
> **The honest gap.** FCM push is implemented and inert: it sends to
> `staff/{email}.fcmTokens`, and nothing writes those tokens because no
> mobile app exists yet. WhatsApp and the in-app centre both work
> today.

## What works today (no server required)

Every important event — new lead, Google Sheet import, lead assignment,
status change, invoice created, payment received — writes a document to
the `notifications` collection, targeted by **department** and/or a
**specific user email**. The bell in the admin top bar shows a live
unread count; the notification center tracks per-user read state. The
CEO/Super Admin sees every event across all departments; everyone else
only sees events for their department or addressed to them personally.

Every notification is also mirrored into `notificationOutbox` — the
queue the API service described below drains for WhatsApp + push delivery.

## WhatsApp via Twilio + FCM push — live on the Coolify API service

The dispatcher is `deliverOutbox` in **`functions/notify-outbox.js`**. It
is not a Cloud Function and needs no Blaze plan: it runs inside the
`server/` service on Coolify (see `COOLIFY_MIGRATION.md`), from two
places —

- the `notificationOutbox` listener in `server/triggers.js`
  (`where delivered == false`), which delivers each new outbox document
  as it is written, and
- the three-minute `sweepOutbox` cron in `server/crons.js`, which
  releases documents held for quiet hours or backed off after a failed
  send. The listener cannot see those, because a held document changes
  no more.

For each document it:

1. Resolves recipients: the specific target user, or all enabled staff
   of the target department, plus System Admins — and always the CEO
   WhatsApp number from **Admin → Settings → WhatsApp & Push
   Notifications**. Test accounts are excluded. WhatsApp goes **only to
   verified numbers** (`staff.phoneVerified == true`).
2. Sends WhatsApp through the **Twilio API** (plain REST — no heavy
   SDK), normalising Pakistani numbers (`0300…` → `+92300…`).
3. Sends FCM push (sound, vibration, badge) to any device tokens the
   mobile app registers into `staff/{email}.fcmTokens`.
4. Marks the outbox document `delivered: true` with per-recipient
   results for auditing.

### Credentials

Twilio credentials are entered in **Admin → Twilio / WhatsApp Setup**
and stored in the write-only Firestore vault `secrets/twilio`
(`functions/twilio.js`). The rules make that document unreadable by any
client; only the Admin SDK on the server reads it. The environment
variables `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN` and
`TWILIO_WHATSAPP_FROM` on the Coolify API app are a fallback, used only
when the vault is empty. `TWILIO_WHATSAPP_FROM` looks like
`whatsapp:+14155238886` — the Twilio sandbox number for testing, your
approved WhatsApp Business sender for production.

There is nothing to deploy for this. GitHub deploys nothing, so there is
no `firebase deploy --only functions` either (the whole point of the Coolify
service is to avoid the Blaze plan), and `functions/index.js` is the
never-deployed Cloud Functions shell kept so the shared modules have a
second host if the project ever does move. A change to the dispatcher
reaches production with the API container's next Coolify deploy.

### Twilio checklist

- Create a Twilio account → get the Account SID + Auth Token.
- For testing: use the **WhatsApp Sandbox** (recipients join once by
  sending the sandbox code).
- For production: register a **WhatsApp Business sender** through
  Twilio and get message templates approved — required for
  business-initiated messages outside the 24-hour session window.

### In-portal controls (no code changes needed)

**Admin → Settings → WhatsApp & Push Notifications**: enable/disable
WhatsApp, enable/disable push, and set the CEO WhatsApp number that
receives everything.

## Mobile OTP verification

Staff profiles already carry `phone` + `phoneVerified`. To activate
real OTP verification, wire either Firebase Phone Auth or a Twilio
Verify flow in a callable function; once `phoneVerified` is set, that
number automatically becomes the user's WhatsApp destination.
