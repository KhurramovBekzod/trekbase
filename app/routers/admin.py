"""Admin pages: reports, treks, customers and bookings."""
from datetime import date

from fastapi import APIRouter, Form, Request
from fastapi.responses import RedirectResponse
from psycopg import errors

from app import validation as check
from app.db import connect
from app.pages import page

router = APIRouter(prefix="/admin")

BOOKING_STATUSES = ["pending", "confirmed", "cancelled", "completed"]

OCCUPANCY = """
    SELECT trek_id, route_name, start_date, guide_name, capacity, taken_places,
           ROUND(100.0 * taken_places / capacity) AS percent
    FROM trek_details
    WHERE start_date > CURRENT_DATE
    ORDER BY start_date, trek_id
"""

# Pivot: one row per month, one column per region.
MONTHLY_REVENUE = """
    SELECT TO_CHAR(p.paid_at, 'YYYY-MM') AS month,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Chui'), 0) AS chui,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Issyk-Kul'), 0) AS issyk_kul,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Naryn'), 0) AS naryn,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Osh'), 0) AS osh,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Talas'), 0) AS talas,
           COALESCE(SUM(p.amount) FILTER (WHERE td.region_name = 'Jalal-Abad'), 0) AS jalal_abad,
           SUM(p.amount) AS total
    FROM payments p
    JOIN bookings b ON b.booking_id = p.booking_id
    JOIN trek_details td ON td.trek_id = b.trek_id
    WHERE b.status <> 'cancelled'
    GROUP BY month
    ORDER BY month DESC
"""

# Two rows: this month first, then the month before. A month without payments gives 0, not a missing row.
MONTH_COMPARISON = """
    WITH months AS (
        SELECT (DATE_TRUNC('month', CURRENT_DATE) - n * INTERVAL '1 month')::DATE AS first_day
        FROM GENERATE_SERIES(0, 1) AS n
    )
    SELECT m.first_day,
           (SELECT COALESCE(SUM(p.amount), 0)
            FROM payments p
            JOIN bookings b ON b.booking_id = p.booking_id
            WHERE b.status <> 'cancelled'
              AND p.paid_at >= m.first_day AND p.paid_at < m.first_day + INTERVAL '1 month') AS money,
           (SELECT COUNT(*)
            FROM bookings b
            WHERE b.status <> 'cancelled'
              AND b.booked_at >= m.first_day AND b.booked_at < m.first_day + INTERVAL '1 month') AS bookings,
           (SELECT COALESCE(SUM(b.group_size), 0)
            FROM bookings b
            WHERE b.status <> 'cancelled'
              AND b.booked_at >= m.first_day AND b.booked_at < m.first_day + INTERVAL '1 month') AS people
    FROM months m
    ORDER BY m.first_day DESC
"""

GUIDE_RANKING = """
    SELECT RANK() OVER (ORDER BY average_rating DESC) AS rank,
           full_name, certification_level, average_rating, review_count
    FROM guide_ratings
    WHERE review_count > 0
    ORDER BY rank, review_count DESC, full_name
"""

POPULAR_ROUTES = """
    SELECT route_name, region_name, COUNT(*) AS treks, SUM(taken_places) AS people
    FROM trek_details
    GROUP BY route_id, route_name, region_name
    ORDER BY people DESC, route_name
    LIMIT 8
"""

UNPAID = """
    SELECT customer_name, email, COUNT(*) AS bookings, SUM(amount_due) AS amount_due,
           MIN(start_date) AS next_start
    FROM booking_details
    WHERE amount_due > 0
    GROUP BY customer_id, customer_name, email
    ORDER BY next_start, customer_name
"""

ALL_TREKS = """
    SELECT trek_id, route_name, guide_name, start_date, end_date, price_per_person,
           capacity, taken_places, free_places
    FROM trek_details
    ORDER BY start_date DESC, trek_id DESC
"""

ROUTES = "SELECT route_id, name, duration_days FROM routes ORDER BY name"

ACTIVE_GUIDES = "SELECT guide_id, full_name FROM guides WHERE is_active ORDER BY full_name"

# Inserts nothing if the guide is not active or the route does not exist.
CREATE_TREK = """
    INSERT INTO treks (route_id, guide_id, start_date, price_per_person, capacity)
    SELECT r.route_id, g.guide_id, %s, %s, %s
    FROM routes r CROSS JOIN guides g
    WHERE r.route_id = %s AND g.guide_id = %s AND g.is_active
    RETURNING trek_id
"""

CUSTOMERS = """
    SELECT c.customer_id, c.full_name, c.email, c.phone, c.country,
           COUNT(b.booking_id) FILTER (WHERE b.status <> 'cancelled') AS bookings,
           COALESCE(SUM(b.paid_amount) FILTER (WHERE b.status <> 'cancelled'), 0) AS paid
    FROM customers c
    LEFT JOIN booking_details b ON b.customer_id = c.customer_id
    WHERE %(search)s::TEXT IS NULL
       OR c.full_name ILIKE %(search)s
       OR c.email ILIKE %(search)s
       OR c.country ILIKE %(search)s
       OR REPLACE(c.phone, ' ', '') ILIKE %(phone)s
    GROUP BY c.customer_id
    ORDER BY c.full_name
"""

BOOKINGS = """
    SELECT booking_id, customer_name, route_name, trek_id, start_date, group_size,
           status, total_price, paid_amount, amount_due
    FROM booking_details
    WHERE %(status)s::TEXT IS NULL OR status = %(status)s
    ORDER BY booked_at DESC, booking_id DESC
"""


def compare_months(this_month, last_month):
    """One entry per number, with the change in percent. There is no percent if last month was 0."""
    result = []
    for key, label in [("money", "Money received"), ("bookings", "New bookings"), ("people", "People booked")]:
        now, before = this_month[key], last_month[key]
        result.append({
            "label": label, "is_money": key == "money", "now": now, "before": before,
            "largest": max(now, before, 1),
            "change": round(100 * (now - before) / before) if before else None,
        })
    return result


@router.get("")
def dashboard(request: Request):
    with connect() as conn:
        reports = {
            "occupancy": conn.execute(OCCUPANCY).fetchall(),
            "revenue": conn.execute(MONTHLY_REVENUE).fetchall(),
            "months": conn.execute(MONTH_COMPARISON).fetchall(),
            "guides": conn.execute(GUIDE_RANKING).fetchall(),
            "routes": conn.execute(POPULAR_ROUTES).fetchall(),
            "unpaid": conn.execute(UNPAID).fetchall(),
        }
    return page(request, "admin_dashboard.html", comparison=compare_months(*reports["months"]), **reports)


def show_treks(request, form, error=None, status=200, created=False):
    with connect() as conn:
        treks = conn.execute(ALL_TREKS).fetchall()
        routes = conn.execute(ROUTES).fetchall()
        guides = conn.execute(ACTIVE_GUIDES).fetchall()
    return page(request, "admin_treks.html", status, treks=treks, routes=routes, guides=guides,
                form=form, error=error, created=created)


@router.get("/treks")
def treks(request: Request, created: str = ""):
    return show_treks(request, {}, created=created == "yes")


@router.post("/treks")
def create_trek(request: Request, route_id: str = Form(""), guide_id: str = Form(""),
                start_date: str = Form(""), price: str = Form(""), capacity: str = Form("")):
    form = {"route_id": route_id, "guide_id": guide_id, "start_date": start_date,
            "price": price, "capacity": capacity}
    try:
        route = check.integer(route_id, "Route")
        guide = check.integer(guide_id, "Guide")
        start = check.day(start_date, "Start date")
        if start <= date.today():
            raise check.InputError("The start date must be in the future.")
        values = (start, check.money(price, "Price", 100_000),
                  check.integer(capacity, "Capacity", 1, 50), route, guide)
        with connect() as conn:
            if conn.execute(CREATE_TREK, values).fetchone() is None:
                raise check.InputError("Please choose a route and an active guide from the lists.")
    except check.InputError as problem:
        return show_treks(request, form, str(problem), 400)
    except errors.UniqueViolation:  # UNIQUE (guide_id, start_date)
        return show_treks(request, form, "This guide already leads a trek that starts on this date.", 409)
    return RedirectResponse("/admin/treks?created=yes", status_code=303)


def show_customers(request, search=""):
    rows, error = [], None
    try:
        wanted = check.text(search, "Search", 100, required=False)
        filters = {
            "search": check.like_pattern(wanted) if wanted else None,
            "phone": check.like_pattern(wanted.replace(" ", "")) if wanted else None,
        }
        with connect() as conn:
            rows = conn.execute(CUSTOMERS, filters).fetchall()
    except check.InputError as problem:
        error = str(problem)
    return page(request, "admin_customers.html", 400 if error else 200, customers=rows,
                search=search.strip(), error=error)


@router.get("/customers")
def customers(request: Request):
    return show_customers(request)


# POST keeps names, emails and phone numbers out of the address bar and the server log.
@router.post("/customers")
def search_customers(request: Request, search: str = Form("")):
    return show_customers(request, search)


@router.get("/bookings")
def bookings(request: Request, status: str = ""):
    rows, error = [], None
    try:
        chosen = check.choice(status, "Status", BOOKING_STATUSES, required=False)
        with connect() as conn:
            rows = conn.execute(BOOKINGS, {"status": chosen}).fetchall()
    except check.InputError as problem:
        error = str(problem)
    return page(request, "admin_bookings.html", 400 if error else 200, bookings=rows, chosen=status,
                statuses=BOOKING_STATUSES, error=error)
