import html
import ipaddress
import json
import logging
import os
import pathlib
import sqlite3
import subprocess

from flask import Flask, make_response, request

app = Flask(__name__)

app.config["DEBUG"] = False

DB_PATH = os.getenv("DB_PATH", "app.db")
READABLE_FILES = {
    "config": pathlib.Path("/app/config.yaml"),
}

logging.basicConfig(level=logging.INFO)


def get_db():
    conn = sqlite3.connect(DB_PATH)
    return conn


@app.route("/")
def index():
    return "Application is running"


@app.route("/user")
def get_user():
    username = request.args.get("name", "")
    conn = get_db()
    cur = conn.cursor()
    rows = cur.execute(
        "SELECT id, name, email FROM users WHERE name = ?",
        (username,),
    ).fetchall()
    conn.close()
    return {"result": rows}


@app.route("/search")
def search():
    q = request.args.get("q", "")
    escaped_query = html.escape(q)
    page = f"<h1>Results for: {escaped_query}</h1>"
    return make_response(page, 200)


@app.route("/ping")
def ping():
    host = request.args.get("host", "127.0.0.1")
    try:
        ipaddress.ip_address(host)
        result = subprocess.run(
            ["ping", "-c", "1", host],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
        return f"Pinged {host}: {result.returncode}"
    except (ValueError, subprocess.TimeoutExpired) as exc:
        return f"Invalid host or timeout: {exc}", 400


@app.route("/backup")
def backup():
    target_name = pathlib.Path(request.args.get("target", "backup.sql")).name
    if not target_name.endswith(".sql"):
        return "Backup file must use .sql extension", 400

    target = pathlib.Path("/tmp") / target_name
    try:
        result = subprocess.run(
            ["pg_dump", "mydb", "-f", str(target)],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        return f"Backup exit code: {result.returncode}", 202
    except FileNotFoundError:
        return "pg_dump is not installed in this container", 503
    except subprocess.TimeoutExpired:
        return "Backup timed out", 504


@app.route("/read")
def read_file():
    file_key = request.args.get("file", "")
    if file_key not in READABLE_FILES:
        allowed = ", ".join(sorted(READABLE_FILES))
        return f"Invalid file parameter. Allowed: {allowed}", 400

    try:
        data = READABLE_FILES[file_key].read_text(encoding="utf-8")
        return f"<pre>{data}</pre>"
    except OSError as exc:
        return str(exc), 500


@app.route("/load")
def load():
    data = request.args.get("data", "")
    if not data:
        return "Data parameter required", 400

    try:
        obj = json.loads(data)
        return f"Loaded object: {obj}"
    except json.JSONDecodeError as exc:
        return f"Invalid JSON: {exc}", 400


@app.route("/calc")
def calc():
    op = request.args.get("op", "add")
    left = request.args.get("left", "0")
    right = request.args.get("right", "0")
    operations = {
        "add": lambda x, y: x + y,
        "sub": lambda x, y: x - y,
        "mul": lambda x, y: x * y,
        "div": lambda x, y: x / y if y != 0 else None,
    }

    if op not in operations:
        return "Invalid operation. Allowed: add, sub, mul, div", 400

    try:
        result = operations[op](float(left), float(right))
        if result is None:
            return "Division by zero", 400
        return str(result)
    except ValueError as exc:
        return f"Invalid number: {exc}", 400


@app.route("/debug")
def debug():
    return {
        "status": "debug endpoint disabled",
    }


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
