from __future__ import annotations

import sqlite3
from pathlib import Path


class Database:
    def __init__(self, path: Path):
        self.path = path

    def connect(self) -> sqlite3.Connection:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        connection = sqlite3.connect(self.path, isolation_level=None)
        connection.row_factory = sqlite3.Row
        connection.execute("PRAGMA foreign_keys = ON")
        connection.execute("PRAGMA journal_mode = WAL")
        return connection

    def initialize(self) -> None:
        with self.connect() as connection:
            connection.executescript("""
                CREATE TABLE IF NOT EXISTS jobs (
                  id TEXT PRIMARY KEY, owner_email TEXT NOT NULL, prompt TEXT NOT NULL,
                  format TEXT NOT NULL CHECK(format IN ('short','long')),
                  status TEXT NOT NULL CHECK(status IN ('queued','generating','awaiting_review','approved','failed','cancelled')),
                  stage TEXT NOT NULL CHECK(stage IN ('intake','scene_plan','render','review','complete','failed')),
                  scene_plan TEXT, retry_count INTEGER NOT NULL DEFAULT 0 CHECK(retry_count BETWEEN 0 AND 1),
                  created_at TEXT NOT NULL, updated_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS job_events (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT NOT NULL REFERENCES jobs(id),
                  actor TEXT NOT NULL, kind TEXT NOT NULL, comment TEXT, created_at TEXT NOT NULL
                );
                CREATE TRIGGER IF NOT EXISTS job_events_no_update BEFORE UPDATE ON job_events
                  BEGIN SELECT RAISE(ABORT, 'events are immutable'); END;
                CREATE TRIGGER IF NOT EXISTS job_events_no_delete BEFORE DELETE ON job_events
                  BEGIN SELECT RAISE(ABORT, 'events are immutable'); END;
                CREATE TABLE IF NOT EXISTS assets (
                  id TEXT PRIMARY KEY, job_id TEXT NOT NULL REFERENCES jobs(id), original_name TEXT NOT NULL,
                  content_type TEXT NOT NULL, stored_name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS job_versions (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT NOT NULL REFERENCES jobs(id),
                  version INTEGER NOT NULL, snapshot TEXT NOT NULL, created_at TEXT NOT NULL,
                  UNIQUE(job_id, version)
                );
                CREATE TABLE IF NOT EXISTS job_scenes (
                  job_id TEXT NOT NULL REFERENCES jobs(id), scene_index INTEGER NOT NULL,
                  prompt TEXT NOT NULL, output_name TEXT NOT NULL, status TEXT NOT NULL CHECK(status IN ('pending','rendering','complete')),
                  created_at TEXT NOT NULL, updated_at TEXT NOT NULL, completed_at TEXT,
                  PRIMARY KEY(job_id, scene_index)
                );
                CREATE TABLE IF NOT EXISTS job_deliveries (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT NOT NULL REFERENCES jobs(id),
                  visibility TEXT NOT NULL CHECK(visibility IN ('private','unlisted')), status TEXT NOT NULL,
                  result TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
                );
            """)
            columns = {row["name"] for row in connection.execute("PRAGMA table_info(jobs)")}
            if "lease_expires_at" not in columns:
                connection.execute("ALTER TABLE jobs ADD COLUMN lease_expires_at TEXT")
