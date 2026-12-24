/**
 * Who may set a staff member's login password, and for whom.
 *
 * The console creates logins with a temporary password. Firestore and
 * the API only accept a VERIFIED address as a staff identity, and a
 * password account made in the browser is not verified, so the new
 * member could sign in and then open nothing; and when the address
 * already had a login, the temporary password shown on screen was never
 * set at all. The server sets the password and marks the address
 * verified instead: the administrator who made the staff record is the
 * one vouching for it, and overwriting the password takes the login
 * away from anyone who had registered the address first.
 *
 * Whoever sets a password can sign in with it. So nobody but the CEO sets
 * the one of a login that holds an option of the CEO's own group (the
 * Accounts desk, vendor statements, every account, posting, costs,
 * profit) which he does not hold himself, or of a record filed as the
 * owner's own ("super").
 */
"use strict";

const access = require("./access.js");

const ok = { ok: true };
const no = (status, error) => ({ ok: false, status, error });
/** "A", "A and B", "A, B and C". */
const inWords = (names) => names.length < 2 ? names.join("")
  : `${names.slice(0, -1).join(", ")} and ${names.at(-1)}`;

/**
 * @param {object} a
 * @param {boolean} a.callerIsSuper
 * @param {object|null} a.caller  the caller's staff record
 * @param {boolean} a.callerHolds the caller holds users.create or users.resetPassword
 * @param {string} a.email        the login being set, lower case
 * @param {object|null} a.target  that address's staff record
 * @param {string[]} a.superAdmins
 * @param {string} a.password
 */
function maySetLogin(a) {
  const email = String(a.email || "");
  const password = String(a.password || "");
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return no(400, "Enter a valid email.");
  }
  if (password.length < 8 || password.length > 128) {
    return no(400, "The temporary password must be 8 characters or more.");
  }
  if ((a.superAdmins || []).includes(email)) return no(403, "not authorised");
  if (!a.target) {
    return no(404, "Save the staff record first, then set the password.");
  }
  if (a.callerIsSuper) return ok;
  const caller = a.caller || {};
  if (caller.enabled !== true) return no(403, "not authorised");
  // Filed as the owner's own: it opens nothing here, but the database
  // and the console still read it so, and it may be a login of his.
  if (["super", "superAdmin"].includes(a.target.department)) {
    return no(403, "Only the CEO can set the password of this login.");
  }
  const more = access.beyond(caller, a.target);
  const above = more.length ? no(403, `This login has ${inWords(more)}, ` +
    "which yours does not. Only the CEO can set its password.") : null;
  if (caller.role === "systemAdmin") return above || ok;
  if (!a.callerHolds) return no(403, "not authorised");
  // A department admin stays inside the department, and never sets the
  // login of an Admin (Manager).
  if (a.target.role === "systemAdmin" ||
      String(a.target.department || "") !== String(caller.department || "")) {
    return no(403, "not authorised");
  }
  if (above) return above;
  // Nor of a colleague who works in a second department as well.
  const mine = access.departmentsOf(caller);
  const others = access.DEPARTMENTS.filter(({ id }) =>
    access.worksIn(a.target, id) && !mine.includes(id));
  return others.length ? no(403, "This person also works in " +
    `${inWords(others.map((d) => d.label))}. Only the CEO or a Manager can ` +
    "set the password.") : ok;
}

module.exports = { maySetLogin };
