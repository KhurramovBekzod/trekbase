"""Calculates the positions for the graph on the reports page. The template draws it as SVG."""
from math import ceil

LEFT, SLOT = 80, 75  # space for the scale on the left, width of one month
MONEY_TOP, MONEY_BOTTOM = 50, 270
BOOKINGS_TOP, BOOKINGS_BOTTOM = 350, 490


def scale(largest):
    """Round steps for the axis, for example 0, 5000, 10000, 15000."""
    step = 1
    while True:
        for factor in (1, 2, 5):
            if largest <= step * factor * 4:
                step *= factor
                steps = max(1, ceil(largest / step))
                return [step * i for i in range(steps + 1)]
        step *= 10


def monthly_graph(months):
    """months: rows with first_day, money, bookings and people, oldest first."""
    money_scale = scale(max(m["money"] for m in months))
    bookings_scale = scale(max(m["bookings"] for m in months))

    def y(value, axis, top, bottom):
        return round(bottom - float(value) / axis[-1] * (bottom - top), 1)

    points = [{
        **m,
        "left": LEFT + i * SLOT,
        "middle": LEFT + i * SLOT + SLOT / 2,
        "money_y": y(m["money"], money_scale, MONEY_TOP, MONEY_BOTTOM),
        "bookings_y": y(m["bookings"], bookings_scale, BOOKINGS_TOP, BOOKINGS_BOTTOM),
    } for i, m in enumerate(months)]
    return {
        "points": points,
        "right": LEFT + len(months) * SLOT,
        "money_lines": [(v, y(v, money_scale, MONEY_TOP, MONEY_BOTTOM)) for v in money_scale],
        "bookings_lines": [(v, y(v, bookings_scale, BOOKINGS_TOP, BOOKINGS_BOTTOM)) for v in bookings_scale],
        "best_money": max(points, key=lambda p: p["money"]),
        "best_bookings": max(points, key=lambda p: p["bookings"]),
    }
