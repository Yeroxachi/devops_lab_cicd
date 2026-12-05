import os
import psycopg
from flask import Flask, request, jsonify

app = Flask(__name__)


def connect():
    return psycopg.connect(
        host="db", dbname=os.environ["POSTGRES_DB"],
        user=os.environ["POSTGRES_USER"],
        password=os.environ["POSTGRES_PASSWORD"],
        connect_timeout=3)


@app.get("/health")
def health():
    try:
        with connect() as conn:
            conn.execute("CREATE TABLE IF NOT EXISTS tasks ("
                         "id SERIAL PRIMARY KEY, title TEXT NOT NULL)")
        return {"status": "ok"}
    except psycopg.Error:
        return {"status": "unavailable"}, 503


@app.get("/tasks")
def list_tasks():
    with connect() as conn:
        rows = conn.execute(
            "SELECT id, title FROM tasks ORDER BY id").fetchall()
    return jsonify([{"id": r[0], "title": r[1]} for r in rows])


@app.post("/tasks")
def create_task():
    data = request.get_json(silent=True)
    title = data.get("title") if isinstance(data, dict) else None
    if not isinstance(title, str) or not 1 <= len(title.strip()) <= 200:
        return {"error": "Invalid title"}, 400
    with connect() as conn:
        row = conn.execute(
            "INSERT INTO tasks(title) VALUES (%s) RETURNING id",
            (title.strip(),)).fetchone()
    return {"id": row[0], "title": title.strip()}, 201
