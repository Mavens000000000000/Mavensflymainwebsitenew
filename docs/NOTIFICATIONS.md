# Notification architecture

## What works today (no server required)

Every important event — new lead, Google Sheet import, lead assignment,
status change, invoice created, payment received — writes a document to
the `notifications` collection, targeted by **department** and/or a
**specific user email**. The bell in the admin top bar shows a live
unread count; the notification center tracks per-user read state. The
CEO/Super Admin sees every event across all departments; everyone else
only sees events for their department or addressed to them personally.

Every notification is also mirrored into `notificationOutbox` — the
queue the Cloud Function below drains for WhatsApp + push delivery.

## WhatsApp via Twilio + FCM push — READY TO DEPLOY

The dispatcher is implemented in **`functions/index.js`** (Node 20,
Firebase Functions v2). It triggers on each new outbox document and:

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

### One-time deployment steps

```bash
# 1. Firebase project must be on the Blaze plan (functions requirement).

# 2. Store Twilio credentials as SECRETS — never in Firestore/app code:
firebase functions:secrets:set TWILIO_ACCOUNT_SID
firebase functions:secrets:set TWILIO_AUTH_TOKEN
firebase functions:secrets:set TWILIO_WHATSAPP_FROM
#    TWILIO_WHATSAPP_FROM example:  whatsapp:+14155238886
#    (Twilio sandbox number for testing, your approved WhatsApp
#     Business sender for production.)

# 3. Deploy:
cd functions && npm install && cd ..
firebase deploy --only functions
```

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
