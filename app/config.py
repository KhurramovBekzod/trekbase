"""Connection settings from the .env file. There is no password here: libpq reads pgpass.conf."""
import os

from dotenv import load_dotenv

load_dotenv()

DB_SETTINGS = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": os.getenv("DB_PORT", "5432"),
    "dbname": os.getenv("DB_NAME", "trekbase"),
    "user": os.getenv("DB_USER", "postgres"),
}
