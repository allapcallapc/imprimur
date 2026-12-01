-- Initial scaffold schema for Imprimur's D1 (SQLite) backend: just a list of
-- frames, enough to prove the app/backend/MCP wiring. Sizes and assigned
-- photos come in later migrations.
create table frames (
  id integer primary key autoincrement,
  name text not null check (length(name) between 1 and 100),
  created_at text not null default (datetime('now'))
);
