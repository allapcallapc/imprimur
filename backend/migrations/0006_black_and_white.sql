-- Black and white photos. A set has a default for its frames
-- (`black_and_white`, 0: colour), and a frame can override it
-- (`black_and_white` on frames: 1 black and white, 0 colour, null: as its
-- set - colour for a frame in no set). The photo itself is never changed:
-- it's shown, and later printed, in grey.
alter table sets add column black_and_white integer not null default 0 check (black_and_white in (0, 1));
alter table frames add column black_and_white integer check (black_and_white in (0, 1));
