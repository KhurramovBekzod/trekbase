"""Checks user input before it reaches the database."""
import re
from datetime import date
from decimal import Decimal, InvalidOperation

DIFFICULTIES = ["easy", "moderate", "hard", "expert"]
PAYMENT_METHODS = ["card", "cash", "transfer"]
MAX_INTEGER = 2_147_483_647  # the largest PostgreSQL INTEGER


class InputError(Exception):
    """The message is shown to the user."""


def text(value, label, max_length, required=True):
    value = value.strip()
    if not value:
        if required:
            raise InputError(f"{label} is required.")
        return None
    if len(value) > max_length:
        raise InputError(f"{label} can have at most {max_length} characters.")
    if not value.isprintable():
        raise InputError(f"{label} contains characters that are not allowed.")
    return value


def integer(value, label, low=1, high=MAX_INTEGER, required=True):
    value = value.strip()
    if not value:
        if required:
            raise InputError(f"{label} is required.")
        return None
    if not re.fullmatch(r"[0-9]{1,10}", value) or not low <= int(value) <= high:
        limits = f" from {low} to {high}" if high != MAX_INTEGER else ""
        raise InputError(f"{label} must be a whole number{limits}.")
    return int(value)


def money(value, label, high):
    try:
        amount = Decimal(value.strip())
    except InvalidOperation:
        raise InputError(f"{label} must be a number.") from None
    if not amount.is_finite() or not 0 < amount <= high or amount != round(amount, 2):
        raise InputError(f"{label} must be above 0, at most {high}, with at most 2 decimals.")
    return amount


def day(value, label, required=True):
    value = value.strip()
    if not value and not required:
        return None
    try:
        return date.fromisoformat(value)
    except ValueError:
        raise InputError(f"{label} must be a valid date.") from None


def email(value):
    value = text(value, "Email", 100).lower()
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", value):
        raise InputError("Please enter a valid email address, for example name@example.com.")
    return value


def phone(value):
    value = text(value, "Phone", 30)
    if not re.fullmatch(r"\+?[0-9 ()-]{6,29}", value):
        raise InputError("Phone may contain only digits, spaces, brackets, + and -.")
    return value


def choice(value, label, allowed, required=True):
    value = value.strip()
    if not value and not required:
        return None
    if value not in allowed:
        raise InputError(f"{label} is not one of the options.")
    return value


def like_pattern(name):
    """%, _ and \\ have a special meaning in ILIKE, so they are escaped to search for them as text."""
    escaped = name.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"
