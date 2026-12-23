"""One place to open a database connection."""
import psycopg
from psycopg.rows import dict_row

from app.config import DB_SETTINGS


def connect():
    """Use as `with connect() as conn:`.

    The block is one transaction: COMMIT when it ends normally, ROLLBACK when an error happens.
    Rows come back as dictionaries, so templates can write row.name.
    """
    return psycopg.connect(**DB_SETTINGS, connect_timeout=5, row_factory=dict_row)
