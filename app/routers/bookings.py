"""Booking a trek, looking up bookings and cancelling. Both changes are transactions."""
from fastapi import APIRouter, Form, Request
from fastapi.responses import RedirectResponse
from psycopg import errors

from app import validation as check
from app.db import connect
from app.pages import not_found, page
from app.routers.public import ITINERARY

router = APIRouter()

TREK_TO_BOOK = """
    SELECT td.*, r.distance_km, r.max_altitude_m, r.description
    FROM trek_details td
    JOIN routes r ON r.route_id = td.route_id
    WHERE td.trek_id = %s AND td.start_date > CURRENT_DATE
"""

# --- The booking transaction, in this order ---
LOCK_TREK = """
    SELECT capacity, price_per_person
    FROM treks
    WHERE trek_id = %s AND start_date > CURRENT_DATE
    FOR UPDATE
"""

FREE_PLACES = "SELECT free_places FROM trek_details WHERE trek_id = %s"

CREATE_CUSTOMER = """
    INSERT INTO customers (full_name, email, phone)
    VALUES (%s, %s, %s)
    ON CONFLICT (email) DO NOTHING
"""

FIND_CUSTOMER = "SELECT customer_id FROM customers WHERE email = %s"

CREATE_BOOKING = """
    INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status)
    VALUES (%s, %s, %s, %s, 'confirmed')
    RETURNING booking_id
"""

CREATE_PAYMENT = "INSERT INTO payments (booking_id, amount, method) VALUES (%s, %s, %s)"

# --- My bookings ---
BOOKINGS_BY_EMAIL = """
    SELECT booking_id, route_name, trek_id, start_date, group_size, status,
           total_price, paid_amount, amount_due,
           status IN ('pending', 'confirmed') AND start_date > CURRENT_DATE AS can_cancel
    FROM booking_details
    WHERE email = %s
    ORDER BY start_date DESC, booking_id DESC
"""

LOCK_BOOKING = """
    SELECT b.booking_id, b.status, t.start_date > CURRENT_DATE AS is_upcoming
    FROM bookings b
    JOIN customers c ON c.customer_id = b.customer_id
    JOIN treks t ON t.trek_id = b.trek_id
    WHERE b.booking_id = %s AND c.email = %s
    FOR UPDATE OF b
"""

CANCEL_BOOKING = "UPDATE bookings SET status = 'cancelled' WHERE booking_id = %s"


class BookingError(Exception):
    """The message is shown to the user."""


def book_trek(trek_id, full_name, email, phone, group_size, method):
    """Everything here is one transaction. Any error undoes all of it."""
    with connect() as conn:
        trek = conn.execute(LOCK_TREK, (trek_id,)).fetchone()
        if trek is None:
            raise BookingError("This trek can no longer be booked.")

        # Count only after the lock: now nobody else can book this trek until we finish.
        free = conn.execute(FREE_PLACES, (trek_id,)).fetchone()["free_places"]
        if free == 0:
            raise BookingError("Sorry, this trek is full.")
        if group_size > free:
            raise BookingError(f"Sorry, only {free} free place{'s' if free != 1 else ''} left "
                               f"and you asked for {group_size}.")

        conn.execute(CREATE_CUSTOMER, (full_name, email, phone))
        customer = conn.execute(FIND_CUSTOMER, (email,)).fetchone()["customer_id"]
        price = trek["price_per_person"]
        booking = conn.execute(CREATE_BOOKING, (trek_id, customer, group_size, price)).fetchone()["booking_id"]
        conn.execute(CREATE_PAYMENT, (booking, group_size * price, method))
        return booking


def cancel_booking(booking_id, email):
    """Also one transaction. The places are free again, because cancelled bookings are not counted."""
    with connect() as conn:
        booking = conn.execute(LOCK_BOOKING, (booking_id, email)).fetchone()
        if booking is None:
            raise BookingError("We found no such booking for this email.")
        if booking["status"] == "cancelled":
            raise BookingError("This booking is already cancelled.")
        if booking["status"] == "completed" or not booking["is_upcoming"]:
            raise BookingError("This trek has already started, so the booking cannot be cancelled.")
        conn.execute(CANCEL_BOOKING, (booking_id,))


def show_form(request, trek_id, form, error=None, status=200):
    try:
        number = check.integer(trek_id, "Trek")
    except check.InputError:
        return not_found(request, "This trek does not exist.")
    with connect() as conn:
        trek = conn.execute(TREK_TO_BOOK, (number,)).fetchone()
        if trek is None:
            return not_found(request, "This trek cannot be booked.")
        nights = conn.execute(ITINERARY, (trek["route_id"],)).fetchall()
    return page(request, "book.html", status, trek=trek, nights=nights, form=form, error=error,
                methods=check.PAYMENT_METHODS)


@router.get("/treks/{trek_id}/book")
def booking_form(request: Request, trek_id: str):
    return show_form(request, trek_id, {"group_size": "1", "method": "card"})


@router.post("/treks/{trek_id}/book")
def submit_booking(request: Request, trek_id: str, full_name: str = Form(""), email: str = Form(""),
                   phone: str = Form(""), group_size: str = Form(""), method: str = Form("")):
    form = {"full_name": full_name, "email": email, "phone": phone,
            "group_size": group_size, "method": method}
    try:
        number = check.integer(trek_id, "Trek")
        with connect() as conn:
            trek = conn.execute(TREK_TO_BOOK, (number,)).fetchone()
        if trek is None:
            raise BookingError("This trek can no longer be booked.")
        book_trek(
            number,
            check.text(full_name, "Name", 100),
            check.email(email),
            check.phone(phone),
            check.integer(group_size, "Group size", 1, trek["capacity"]),
            check.choice(method, "Payment method", check.PAYMENT_METHODS),
        )
    except check.InputError as problem:
        return show_form(request, trek_id, form, str(problem), 400)
    except BookingError as problem:
        return show_form(request, trek_id, form, str(problem), 409)
    except errors.CheckViolation:  # the trigger is the last line of defence
        return show_form(request, trek_id, form, "Sorry, there are not enough free places.", 409)
    # Redirect, so that reloading the page does not book twice.
    return RedirectResponse(f"/treks/{number}?booked=yes", status_code=303)


def show_bookings(request, email, message=None, error=None, status=200):
    bookings = None
    try:
        address = check.email(email)
        with connect() as conn:
            bookings = conn.execute(BOOKINGS_BY_EMAIL, (address,)).fetchall()
    except check.InputError as problem:
        error, status = error or str(problem), 400
    return page(request, "my_bookings.html", status, email=email, bookings=bookings,
                message=message, error=error)


@router.get("/my-bookings")
def my_bookings(request: Request):
    return page(request, "my_bookings.html", email="", bookings=None, message=None, error=None)


# POST keeps the email out of the address bar and the server log.
@router.post("/my-bookings")
def find_bookings(request: Request, email: str = Form("")):
    return show_bookings(request, email)


@router.post("/my-bookings/cancel")
def cancel(request: Request, email: str = Form(""), booking_id: str = Form("")):
    try:
        number = check.integer(booking_id, "Booking")
        cancel_booking(number, check.email(email))
    except check.InputError as problem:
        return show_bookings(request, email, error=str(problem), status=400)
    except BookingError as problem:
        return show_bookings(request, email, error=str(problem), status=409)
    return show_bookings(request, email, message=f"Booking {number} is cancelled. Its places are free again.")
