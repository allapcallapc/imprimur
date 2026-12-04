-- A frame's photo opening: the window the photo shows through (inside the
-- mat, if the frame has one) - the area a print has to cover. It's centred
-- in the frame. Both null until it's known; set together (checked by the
-- Worker, along with fitting inside the frame's outer size).
alter table frames add column opening_width_mm real check (opening_width_mm > 0);
alter table frames add column opening_height_mm real check (opening_height_mm > 0);
