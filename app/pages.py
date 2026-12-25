"""Renders the HTML templates."""
from pathlib import Path

from fastapi.templating import Jinja2Templates

templates = Jinja2Templates(directory=Path(__file__).parent / "templates")
# Added to the address of style.css. It changes with the file, so browsers never show an old design.
STYLE_FILE = Path(__file__).parent / "static" / "style.css"
templates.env.globals["style_version"] = lambda: int(STYLE_FILE.stat().st_mtime)
templates.env.filters["money"] = lambda value: f"${value:,.2f}"
templates.env.filters["day"] = lambda value: f"{value.day} {value:%b %Y}"


def page(request, name, status=200, **data):
    return templates.TemplateResponse(request, name, data, status_code=status)


def not_found(request, message):
    return page(request, "error.html", 404, title="Not found", message=message)
