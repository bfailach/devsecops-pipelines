"""Notes API: a small service that the DevSecOps pipeline protects.

The app is intentionally simple. The point of this repo is the pipeline
around it, so the code here shows a few secure defaults that the scanners
check for:

* configuration and secrets come from environment variables, never from code
* every SQL query is parameterized
* input is validated by Pydantic models with length limits
* responses carry basic security headers
"""

from __future__ import annotations

import os
import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager

from fastapi import FastAPI, HTTPException, Request, Response
from pydantic import BaseModel, Field

DB_PATH = os.environ.get("NOTES_DB_PATH", "notes.db")

app = FastAPI(title="Notes API", version="1.0.0", docs_url="/docs", redoc_url=None)


class NoteIn(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    body: str = Field(default="", max_length=5_000)


class NoteOut(NoteIn):
    id: int


@contextmanager
def get_db() -> Iterator[sqlite3.Connection]:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def init_db() -> None:
    with get_db() as db:
        db.execute(
            "CREATE TABLE IF NOT EXISTS notes ("
            "id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, body TEXT NOT NULL)"
        )


init_db()


@app.middleware("http")
async def security_headers(request: Request, call_next) -> Response:
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Cache-Control"] = "no-store"
    return response


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/notes", response_model=NoteOut, status_code=201)
def create_note(note: NoteIn) -> NoteOut:
    with get_db() as db:
        cur = db.execute(
            "INSERT INTO notes (title, body) VALUES (?, ?)", (note.title, note.body)
        )
        return NoteOut(id=cur.lastrowid, **note.model_dump())


@app.get("/notes", response_model=list[NoteOut])
def list_notes(q: str | None = None) -> list[NoteOut]:
    with get_db() as db:
        if q:
            rows = db.execute(
                "SELECT id, title, body FROM notes WHERE title LIKE ? ORDER BY id",
                (f"%{q}%",),
            ).fetchall()
        else:
            rows = db.execute("SELECT id, title, body FROM notes ORDER BY id").fetchall()
    return [NoteOut(**dict(r)) for r in rows]


@app.get("/notes/{note_id}", response_model=NoteOut)
def get_note(note_id: int) -> NoteOut:
    with get_db() as db:
        row = db.execute(
            "SELECT id, title, body FROM notes WHERE id = ?", (note_id,)
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="Note not found")
    return NoteOut(**dict(row))


@app.delete("/notes/{note_id}", status_code=204)
def delete_note(note_id: int) -> Response:
    with get_db() as db:
        cur = db.execute("DELETE FROM notes WHERE id = ?", (note_id,))
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="Note not found")
    return Response(status_code=204)
