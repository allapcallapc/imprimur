-- How each frame's photo is cropped to the shape it shows in (its photo
-- opening, else the whole frame). The photo is first scaled to just cover
-- that shape, then zoomed by `photo_crop_zoom` (1: not zoomed), and
-- `photo_crop_x`/`photo_crop_y` say which part shows: -1 the left/top edge
-- of the photo, 0 its centre, 1 its right/bottom edge (Flutter's
-- Alignment). So a crop never points outside the photo, and still means
-- something if the opening changes shape.
--
-- All three are null for the default (centred, not zoomed), and cleared
-- whenever the frame gets another photo or loses it.
alter table frames add column photo_crop_zoom real check (photo_crop_zoom >= 1);
alter table frames add column photo_crop_x real check (photo_crop_x between -1 and 1);
alter table frames add column photo_crop_y real check (photo_crop_y between -1 and 1);
