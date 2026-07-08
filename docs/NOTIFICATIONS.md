# Notification architecture

## What works today (no server required)

Every important event — new lead, Google Sheet import, lead assignment,
status change, invoice created, payment received — writes a document to
the `notifications` collection, targeted by **department** and/or a
**specific user email**. The bell in the admin top bar shows a live
unread count; the notification center tracks per-user read state. The
CEO/Super Admin sees every event across all departments; everyone else
only sees events for their department or addressed to them personally.

## External delivery (push + WhatsApp) — server component required

Real mobile push (FCM) and WhatsApp messages **cannot be sent securely
from a browser/client app** — they require server credentials that must
never ship inside the app. The groundwork is already in place:

- Every notification is mirrored into `notificationOutbox` with
  `channels: [push, whatsapp]` and `delivered: false`.
- Staff profiles carry `phone` and `phoneVerified` fields; once OTP
  verification is wired to a provider, the verified number becomes the
  official WhatsApp destination.

To go live, deploy a small Cloud Function (Blaze plan) that:

1. Triggers on `notificationOutbox` document creation.
2. Sends FCM push to the target users' device tokens (store tokens in
   `staff/{email}.fcmTokens` from the mobile app) — sound, vibration,
   badge and deep link are configured in the FCM payload.
3. Sends the WhatsApp template message via the WhatsApp Business Cloud
   API (or Twilio) to each target user's **verified** number.
4. Marks the outbox document `delivered: true`.

Mobile OTP verification similarly needs either Firebase Phone Auth or
an SMS/WhatsApp OTP provider; the profile fields and UI flags are ready
for it.
