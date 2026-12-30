"""A small web app: shows which replica answered, and counts visits in PostgreSQL."""
import os
import socket

import psycopg
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import DefaultAzureCredential
from flask import Flask

app = Flask(__name__)

# Remembers its token and gets a new one shortly before it expires.
credential = DefaultAzureCredential()
TOKEN_SCOPE = "https://ossrdbms-aad.database.windows.net/.default"


def connect():
    """Opens a connection as the managed identity, with a token as the password.

    The server, user, database and TLS settings come from the PG... environment variables.
    """
    token = credential.get_token(TOKEN_SCOPE).token
    return psycopg.connect(password=token, connect_timeout=5)


@app.get("/")
def home():
    return f"Hello from {socket.gethostname()}\n"


@app.get("/health")
def health():
    # Says only that the app can answer. It doesn't check the database, so a database fault can't get the app restarted.
    return "ok\n"


@app.get("/visits")
def visits():
    if not os.environ.get("PGHOST"):
         # Switched off on purpose, so not a server error. A 503 here would set off the alert.
        return "The database is switched off\n", 404
    try:
        with connect() as conn:
            conn.execute("INSERT INTO visits (host) VALUES (%s)", (socket.gethostname(),))
            count = conn.execute("SELECT count(*) FROM visits").fetchone()[0]
    except (psycopg.Error, ClientAuthenticationError):
        # The detail goes to the log, not to the visitor.
        app.logger.exception("visits failed")
        return "The database isn't available\n", 503
    return f"Visits: {count}\n"
    