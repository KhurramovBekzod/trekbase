"""Public pages: search for treks and look at one trek."""
from fastapi import APIRouter, Request
from psycopg import sql

from app import validation as check
from app.db import connect
from app.pages import not_found, page

router = APIRouter()

# A column name cannot be a parameter, so the user picks a key and we look up the column here.
SORT_COLUMNS = {
    "date": "start_date",
    "price": "price_per_person",
    "length": "duration_days",
    "name": "route_name",
}

REGIONS = "SELECT region_id, name FROM regions ORDER BY name"

# A filter that is not used arrives as NULL and is skipped.
SEARCH_TREKS = sql.SQL("""
    SELECT trek_id, route_name, region_name, difficulty, duration_days,
           start_date, end_date, price_per_person, capacity, free_places
    FROM trek_details
    WHERE start_date > CURRENT_DATE
      AND (%(region)s::INTEGER IS NULL OR region_id = %(region)s)
      AND (%(difficulty)s::TEXT IS NULL OR difficulty = %(difficulty)s)
      AND (%(date_from)s::DATE IS NULL OR start_date >= %(date_from)s)
      AND (%(date_to)s::DATE IS NULL OR start_date <= %(date_to)s)
      AND (%(name)s::TEXT IS NULL OR route_name ILIKE %(name)s)
    ORDER BY {sort_column}, trek_id
""")

TREK = """
    SELECT td.*, r.distance_km, r.max_altitude_m, r.description,
           td.start_date > CURRENT_DATE AS is_upcoming
    FROM trek_details td
    JOIN routes r ON r.route_id = td.route_id
    WHERE td.trek_id = %s
"""

ITINERARY = """
    SELECT night_number, hut_name, altitude_m, beds
    FROM route_itinerary
    WHERE route_id = %s
    ORDER BY night_number
"""

GUIDE = """
    SELECT g.full_name, g.certification_level,
           STRING_AGG(l.name, ', ' ORDER BY l.name) AS languages
    FROM guides g
    LEFT JOIN guide_languages gl ON gl.guide_id = g.guide_id
    LEFT JOIN languages l ON l.language_id = gl.language_id
    WHERE g.guide_id = %s
    GROUP BY g.guide_id
"""

# The average comes from a window function, so one query gives both the reviews and the average.
ROUTE_REVIEWS = """
    SELECT rv.rating, rv.comment, rv.created_at, c.full_name,
           ROUND(AVG(rv.rating) OVER (), 1) AS average_rating
    FROM reviews rv
    JOIN bookings b ON b.booking_id = rv.booking_id
    JOIN treks t ON t.trek_id = b.trek_id
    JOIN customers c ON c.customer_id = b.customer_id
    WHERE t.route_id = %s
    ORDER BY rv.created_at DESC
"""


def like_pattern(name):
    """%, _ and \\ have a special meaning in ILIKE, so they are escaped to search for them as text."""
    escaped = name.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"


@router.get("/")
def home(request: Request, region: str = "", difficulty: str = "", date_from: str = "",
         date_to: str = "", q: str = "", sort: str = "date"):
    form = {"region": region, "difficulty": difficulty, "date_from": date_from,
            "date_to": date_to, "q": q, "sort": sort}
    treks, error = [], None
    with connect() as conn:
        regions = conn.execute(REGIONS).fetchall()
        try:
            name = check.text(q, "Route name", 60, required=False)
            filters = {
                "region": check.integer(region, "Region", required=False),
                "difficulty": check.choice(difficulty, "Difficulty", check.DIFFICULTIES, required=False),
                "date_from": check.day(date_from, "From date", required=False),
                "date_to": check.day(date_to, "To date", required=False),
                "name": like_pattern(name) if name else None,
            }
            if filters["date_from"] and filters["date_to"] and filters["date_from"] > filters["date_to"]:
                raise check.InputError("The from date must not be after the to date.")
            column = SORT_COLUMNS[check.choice(sort, "Sort order", SORT_COLUMNS)]
            query = SEARCH_TREKS.format(sort_column=sql.Identifier(column))
            treks = conn.execute(query, filters).fetchall()
        except check.InputError as problem:
            error = str(problem)
    return page(request, "home.html", 400 if error else 200, treks=treks, regions=regions, form=form,
                error=error, difficulties=check.DIFFICULTIES, sort_options=SORT_COLUMNS)


@router.get("/photo-credits")
def photo_credits(request: Request):
    return page(request, "photo_credits.html")


@router.get("/treks/{trek_id}")
def trek_detail(request: Request, trek_id: str, booked: str = ""):
    try:
        number = check.integer(trek_id, "Trek")
    except check.InputError:
        return not_found(request, "This trek does not exist.")
    with connect() as conn:
        trek = conn.execute(TREK, (number,)).fetchone()
        if trek is None:
            return not_found(request, "This trek does not exist.")
        nights = conn.execute(ITINERARY, (trek["route_id"],)).fetchall()
        guide = conn.execute(GUIDE, (trek["guide_id"],)).fetchone()
        reviews = conn.execute(ROUTE_REVIEWS, (trek["route_id"],)).fetchall()
    return page(request, "trek.html", trek=trek, nights=nights, guide=guide, reviews=reviews,
                booked=booked == "yes")
