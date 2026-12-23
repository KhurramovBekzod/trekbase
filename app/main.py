"""TrekBase web app. Start it with: uvicorn app.main:app --reload"""
import logging
from pathlib import Path

import psycopg
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.staticfiles import StaticFiles
from starlette.exceptions import HTTPException

from app.pages import page
from app.routers import admin, bookings, public

log = logging.getLogger("uvicorn.error")

app = FastAPI(title="TrekBase", docs_url=None, redoc_url=None, openapi_url=None)
app.mount("/static", StaticFiles(directory=Path(__file__).parent / "static"), name="static")
app.include_router(public.router)
app.include_router(bookings.router)
app.include_router(admin.router)


# Users see a friendly page, the details go only to the server log.
@app.exception_handler(psycopg.OperationalError)
def database_unavailable(request: Request, error: psycopg.OperationalError):
    log.error("Database unavailable: %s", error)
    return page(request, "error.html", 503, title="Database not available",
                message="We cannot reach the database right now. Please try again in a moment.")


@app.exception_handler(psycopg.Error)
def database_error(request: Request, error: psycopg.Error):
    log.error("Database error: %s", error)
    return page(request, "error.html", 500, title="Something went wrong",
                message="The request could not be completed. Nothing was saved.")


@app.exception_handler(Exception)
def unexpected_error(request: Request, error: Exception):
    return page(request, "error.html", 500, title="Something went wrong",
                message="The request could not be completed.")


@app.exception_handler(HTTPException)
def http_error(request: Request, error: HTTPException):
    message = "This page does not exist." if error.status_code == 404 else "This request is not possible."
    return page(request, "error.html", error.status_code, title="Page not available", message=message)


@app.exception_handler(RequestValidationError)
def bad_request(request: Request, error: RequestValidationError):
    return page(request, "error.html", 400, title="Page not available",
                message="The request was not understood.")
