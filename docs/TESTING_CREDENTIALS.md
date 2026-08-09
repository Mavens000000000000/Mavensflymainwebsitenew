# ⚠️ DEVELOPMENT / TESTING CREDENTIALS ONLY

**The portal is already live.** These accounts are not waiting to become a
problem before launch — they work right now, on the real site, and they all
share the one password printed below.

Delete or disable every one of them: Firebase console → Authentication →
Users → search `mavensfly.dev` → ⋮ → Delete account. The same steps, spelled
out, are Task 0 in [OWNER-TODO.md](OWNER-TODO.md).

This file being in a private repository is not the same as the accounts
being safe: anyone ever given access to this code, now or later, has
eleven working logins to the customer portal. Once the accounts are gone,
delete this file.

## How to create them

Sign in as the Super Admin (CEO), open **Admin → User Management** and
press **“Create test users (dev)”**. One clearly-marked TEST account is
created per department plus a System Admin. Every test account is
flagged `TEST — dev only` in the user list.

## Credential list

Shared temporary password for **all** test accounts:

```
MavensFly@Test2026
```

| Role | Email | Department |
|---|---|---|
| System Admin | `sysadmin.test@mavensfly.dev` | (all access) |
| Department Admin | `sales.test@mavensfly.dev` | Sales Department |
| Department Admin | `umrah.test@mavensfly.dev` | Umrah Packages |
| Department Admin | `visas.test@mavensfly.dev` | Visa Department |
| Department Admin | `hotels.test@mavensfly.dev` | Hotels Department |
| Department Admin | `ticketing.test@mavensfly.dev` | Ticketing Department |
| Department Admin | `grouptickets.test@mavensfly.dev` | Group Tickets |
| Department Admin | `transport.test@mavensfly.dev` | Transport Department |
| Department Admin | `tours.test@mavensfly.dev` | International Tours |
| Department Admin | `accounts.test@mavensfly.dev` | Accounts & Finance |
| Department Admin | `hr.test@mavensfly.dev` | HR Department |

Each Department Admin test account carries the built-in **Department
Admin** permission profile (full control inside its own department,
including creating sub-users — but never a System Admin, and never
permissions it does not hold itself).

## Real production accounts

Production users are created individually from **User Management** with
their own temporary password; they are forced to set a private password
on first login. Public registration does not exist.
