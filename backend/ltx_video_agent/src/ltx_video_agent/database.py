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
                  attempt INTEGER NOT NULL DEFAULT 1 CHECK(attempt >= 1),
                  created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
                  lease_expires_at TEXT, lease_owner TEXT
                );
                CREATE TABLE IF NOT EXISTS job_events (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT NOT NULL REFERENCES jobs(id),
                  actor TEXT NOT NULL, kind TEXT NOT NULL, comment TEXT, attempt INTEGER NOT NULL DEFAULT 1,
                  created_at TEXT NOT NULL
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
                CREATE TABLE IF NOT EXISTS job_attempt_scenes (
                  job_id TEXT NOT NULL REFERENCES jobs(id), attempt INTEGER NOT NULL,
                  scene_index INTEGER NOT NULL, prompt TEXT NOT NULL, output_name TEXT NOT NULL,
                  status TEXT NOT NULL CHECK(status IN ('pending','rendering','complete')),
                  created_at TEXT NOT NULL, updated_at TEXT NOT NULL, completed_at TEXT,
                  PRIMARY KEY(job_id, attempt, scene_index)
                );
                CREATE TABLE IF NOT EXISTS job_attempts (
                  job_id TEXT NOT NULL REFERENCES jobs(id), attempt INTEGER NOT NULL,
                  created_at TEXT NOT NULL, PRIMARY KEY(job_id, attempt)
                );
                CREATE TABLE IF NOT EXISTS job_deliveries (
                  id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT NOT NULL REFERENCES jobs(id),
                  attempt INTEGER NOT NULL DEFAULT 1, visibility TEXT NOT NULL CHECK(visibility IN ('private','unlisted')), status TEXT NOT NULL,
                  result TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
                );
            """)
            columns = {row["name"] for row in connection.execute("PRAGMA table_info(jobs)")}
            if "lease_expires_at" not in columns:
                connection.execute("ALTER TABLE jobs ADD COLUMN lease_expires_at TEXT")
            if "lease_owner" not in columns:
                connection.execute("ALTER TABLE jobs ADD COLUMN lease_owner TEXT")
            if "attempt" not in columns:
                connection.execute("ALTER TABLE jobs ADD COLUMN attempt INTEGER NOT NULL DEFAULT 1")
            event_columns = {row["name"] for row in connection.execute("PRAGMA table_info(job_events)")}
            if "attempt" not in event_columns:
                connection.execute("ALTER TABLE job_events ADD COLUMN attempt INTEGER NOT NULL DEFAULT 1")
            delivery_columns = {row["name"] for row in connection.execute("PRAGMA table_info(job_deliveries)")}
            if "attempt" not in delivery_columns:
                connection.execute("ALTER TABLE job_deliveries ADD COLUMN attempt INTEGER NOT NULL DEFAULT 1")
            connection.execute(
                "INSERT OR IGNORE INTO job_attempts (job_id, attempt, created_at) SELECT id, attempt, created_at FROM jobs"
            )
