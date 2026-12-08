# Two new screens for your approval

Transport dispatch and hotel check-ins, for the Sales and Operations staff console.

**These are pictures only. Nothing has been built. Nothing in the live system has changed.**

Every name, phone number, flight, hotel and reference in the pictures is invented.

The pictures:

- `transport-dispatch-1440.png` (computer) and `transport-dispatch-390.png` (phone)
- `hotel-checkin-1440.png` (computer) and `hotel-checkin-390.png` (phone)

Please look at the pictures, then answer the numbered questions. Each question has a recommended answer. If you agree with all of them, "approve as recommended" is enough.

---

## Screen 1: Transport dispatch

### What it is for

One place to see every transfer of the day, so that no pick-up is missed.

### Who uses it

The Sales and Operations staff who arrange transport. You and the managers can look at any time. Drivers do not use it.

### What it shows

- Every transfer with a pick-up on the chosen day. A transfer is a transport line on a booking.
- Four counts at the top: Trips today, Not assigned, On the road, Completed.
- Three day buttons on the dark blue band at the top: Today, Tomorrow, Pick a date.
- One line that says how a status changes. The list of status steps is beside it.
- Three views: Board, List, Calendar. A clock shows Saudi time and Lahore time.
- A board. There is one column for each status. Each trip is one card. Open trips are in the first row. Finished and closed trips are in the second row.
- On each card: pick-up time, from and to, flight number with its time and terminal, lead passenger and number of passengers, vehicle, driver name and phone, booking reference.
- Under the reference, each card shows who made the last change and when.
- One button on each card. It moves the trip to the next status. The button is dark on a trip that still needs a driver. On the other trips it is white.
- A trip with no driver shows an amber "No driver assigned" and the button "Assign driver".
- A trip that starts within 2 hours shows an amber "Starts in ..." label. A later trip shows the same label in grey.
- If a trip starts within 2 hours and has no driver, the whole card gets an amber outline. It is the first card on the board.
- A trip on the road shows a blue label instead: "Pick-up in ..." or "Drop-off about ...".
- A note written by staff, for example "Flight delayed", shows on the card with the name of the person who wrote it and the time.
- A cancelled trip and a no-show show the reason on the card.
- Under the board there is a day timeline, from 00:00 to 24:00. It has one row for each driver and one row for trips with no driver. This is how the Calendar view will show the day.
- The pictures show the Board view. The List and Calendar views are not drawn yet.
- Pressing a card opens the trip. The less common actions are there: cancel, no-show, change the driver, add a note.
- On a phone the cards are in one column, in the same order. The list of status steps is at the bottom of the page.

### The status steps

**Requested › Driver assigned › On the way › Picked up › Dropped › Completed**

Two more, used when needed: **Cancelled** and **No-show**.

- Requested: the trip is on a booking. It has no driver yet.
- Driver assigned: a driver is named.
- On the way: the driver is going to the pick-up place.
- Picked up: the passengers are in the vehicle.
- Dropped: the passengers have arrived.
- Completed: the office has checked the trip and closed it.
- Cancelled: the trip will not happen.
- No-show: the driver went, but the passengers did not come.

Every change is made by a staff member. Every change is stamped with who and when. Nothing moves by itself.

### Already stored today, can be shown at once

Each transport line on a booking already holds:

- Pick-up place, drop-off place and route
- Pick-up date and time, drop-off date and time
- Vehicle
- Number of passengers
- Driver phone
- Transport company and its reference
- The booking reference and the customer name (the customer is shown as the lead passenger)

So a simple list of the day's transfers could be shown straight away.

### Must be added before the board can work

New items on the transport part of the booking form:

1. Airport
2. Terminal
3. Flight number
4. Flight arrival time or departure time
5. Driver name

New items the board itself keeps:

6. Trip status (the eight steps above)
7. Who changed the status and when, kept for every change
8. Staff note on a trip, with who wrote it and when
9. Reason, when a trip is marked Cancelled or No-show

Good to know:

- Flight times are typed by staff. The screen does not follow flights by itself.
- Today the driver's name cannot be typed on a booking, so the "Driver" line on the transport voucher is empty. The new Driver name item would let the voucher print it.

### Decisions for you

1. **Who may change a trip's status?**
   Recommended: every Sales and Operations staff member who can already edit bookings. Drivers get no login for now.

2. **Which clock are pick-up times written in?** Lahore is 2 hours ahead of Saudi Arabia.
   Recommended: the local time of the pick-up place, the same time that prints on the voucher. The board shows Saudi time and Lahore time side by side.

3. **When does a trip count as "starting soon"?**
   Recommended: 2 hours before pick-up. If it still has no driver then, the card turns amber and the bell at the top of the console alerts the team.

4. **Do you want a saved list of drivers?**
   Recommended: yes. Name, phone and usual vehicle. Staff then pick a driver instead of typing, and the timeline can show one row for each driver.

5. **Flight times: typed by staff, or followed automatically?**
   Recommended: typed by staff for now, with a note such as "Flight delayed" when a flight changes. Automatic flight tracking is a paid outside service and can be added later. If the same booking also has a flight ticket, the flight number can be copied from it, so staff do not type it twice.

6. **May staff move a trip back one step to fix a mistake?**
   Recommended: yes, one step back, with a short reason. It is recorded like every other change.

7. **Is a reason required for Cancelled and No-show?**
   Recommended: yes, one short line.

8. **Do you want both Dropped and Completed?**
   Recommended: yes. Dropped means the passengers have arrived. Completed means the office has checked the trip and closed it.

9. **Cancelled is already on every booking line today. Use that one?**
   Recommended: yes. The board adds only the new steps. Staff then never cancel the same trip in two places.

---

## Screen 2: Hotel check-ins

### What it is for

To know, every day, who arrives, who is in house and who leaves. And to keep a true record of who was marked as arrived, by whom and when.

### Who uses it

The Sales and Operations staff who look after guests during their stay. You and the managers can look at any time.

### What it shows

- Every hotel stay that touches the chosen day. A stay is a hotel line on a booking.
- Four counts at the top: Arriving today, In house, Leaving today, No confirmation number.
- Three day buttons on the dark blue band at the top: Today, Tomorrow, Pick a date.
- One line that says how a status changes. The list of statuses is beside it.
- Four lists: Arrivals, In house, Departures, All.
- Stays that need attention come first. Stays already checked in go to the end.
- For each stay: guest and number of guests, hotel and city, room, meal plan, check-in, check-out, nights, confirmation number, booking reference, status.
- One button for each stay. On the Arrivals list it says "Mark checked in". On the In house and Departures lists it says "Mark checked out".
- The button is dark on a stay that was not marked on its day. On the other stays it is white.
- A stay with no confirmation number is marked in amber. The table says "None yet" where the number should be. The phone card says "No confirmation number".
- A stay that nobody marked on its day stays on the Arrivals list with an amber flag, for example "Not marked: was due yesterday". Its status still says Confirmed. The screen did not change it.
- After a button is pressed, the stay shows who pressed it and when, for example "by Sana K. · 14:10".
- On a computer the stays are a table. On a phone the same stays are cards, and the list of statuses is at the bottom of the page.
- The pictures show the Arrivals list. In house, Departures and All use the same layout.
- Pressing a stay opens it. No-show, Cancelled and Left early are chosen there.

### The status list

**Reserved › Confirmed › Checked in › Checked out**

Three more, used when needed: **No-show**, **Cancelled**, **Left early**.

- Reserved: the room is asked for. The hotel has not confirmed yet.
- Confirmed: the hotel has confirmed.
- Checked in: staff marked the guest as arrived.
- Checked out: staff marked the guest as left.
- No-show: the guest did not arrive.
- Cancelled: the stay will not happen.
- Left early: the guest left before the check-out date.

**A status changes only when a member of staff presses the button. Nothing changes by itself when a date passes.**

### Already stored today, can be shown at once

Each hotel line on a booking already holds:

- Hotel name, city and country
- Check-in date and check-out date (the number of nights is counted from them)
- Rooms and room type
- Adults and children
- Meal plan
- Hotel confirmation number
- Supplier
- The booking reference and the customer name (the customer is shown as the guest)

So lists of today's arrivals and departures could be shown straight away, to read. The buttons and the statuses need the new items below.

### Must be added before the screen can work

Nothing new has to be typed on the booking form for this screen. The new items are filled in by the buttons:

1. Stay status (the seven statuses above)
2. Who changed the status and when, kept for every change
3. Real check-in date and time, taken when "Mark checked in" is pressed
4. Real check-out date and time, taken when "Mark checked out" is pressed
5. Reason for No-show, Cancelled or Left early
6. Real leaving date, when a stay is marked Left early

Good to know:

- Guest names for each room are not stored today. So the status is for the whole stay, not for each room.
- The hotel's reception phone is not on the booking form today. It could be added later, so staff can call the hotel from this screen.

### Decisions for you

1. **Who may press "Mark checked in" and "Mark checked out"?**
   Recommended: every Sales and Operations staff member who can already edit bookings.

2. **What must staff do before they press?**
   Recommended: confirm with the guest or the hotel, by phone or WhatsApp, then press. The screen keeps the name and the time.

3. **May a stay be marked Checked in while it has no confirmation number?**
   Recommended: yes, because the guest may really be in the room. The amber warning stays until the number is typed.

4. **One status for the whole stay, or one for each room?**
   Recommended: one for the whole stay for now.

5. **Reserved, Confirmed and Cancelled are already on every booking line today** (as "On request", "Confirmed" and "Cancelled"). **Use those?**
   Recommended: yes. Add only the new ones: Checked in, Checked out, No-show, Left early. Staff then never set the same thing twice.

6. **May a wrong press be undone?**
   Recommended: yes, with a short reason. The undo is recorded.

7. **A stay nobody marked: should the bell also alert the team?**
   Recommended: yes, the next morning. The stay keeps its amber flag until someone marks it Checked in, No-show or Cancelled.

8. **For Left early, record the real leaving date and a reason?**
   Recommended: yes. It is needed if a refund is discussed.

---

## If you approve

1. The new items are added. Five of them are new boxes on the transport part of the booking form.
2. The two screens are built to match these pictures.
3. They are tested away from the live system.
4. You see them once more before anything goes live.
