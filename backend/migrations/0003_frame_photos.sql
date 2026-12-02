-- The photo currently assigned to each frame. The image itself lives in the
-- R2 bucket bound as PHOTOS (see wrangler.toml.example); the frame keeps
-- only where to find it (`photo_key`), what kind of image it is, and when
-- it was assigned. All three are null while a frame has no photo.
--
-- A new photo always gets a new key, so replacing a frame's photo never
-- overwrites the object a client may still be reading.
alter table frames add column photo_key text;
alter table frames add column photo_content_type text;
alter table frames add column photo_assigned_at text;
