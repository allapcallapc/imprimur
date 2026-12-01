-- Frame sets: a named group of frames hung together on a wall (e.g. the
-- living room gallery wall), and each frame's outer size and position
-- inside its set so the app can draw the set to scale.
--
-- Sizes and positions are always stored in millimetres; `unit` only records
-- which unit the frame's size was entered in ('in' or 'cm'), so the app can
-- show it back the same way. A frame can be in no set (set_id null), in
-- which case it has no position either.
create table sets (
  id integer primary key autoincrement,
  name text not null check (length(name) between 1 and 100),
  created_at text not null default (datetime('now'))
);

-- Existing rows (placeholder frames from the initial scaffold) get a
-- default 8x10 in size so every frame has one.
alter table frames add column width_mm real not null default 203.2 check (width_mm > 0);
alter table frames add column height_mm real not null default 254 check (height_mm > 0);
alter table frames add column unit text not null default 'in' check (unit in ('in', 'cm'));
alter table frames add column set_id integer references sets (id) on delete set null;
alter table frames add column x_mm real;
alter table frames add column y_mm real;

create index frames_set_id on frames (set_id);
