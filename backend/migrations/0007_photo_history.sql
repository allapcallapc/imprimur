-- The photos a frame held before its current one. When a frame's photo is
-- replaced or removed, it moves here (its R2 object is kept) instead of
-- being deleted: when it was in the frame (`assigned_at` up to
-- `removed_at`, the same timestamps as frames.photo_assigned_at) and how it
-- was cropped then. Putting one back makes it the frame's photo again and
-- keeps this row, so the history still shows when it was there before -
-- one image can then have several rows, and its R2 object is deleted only
-- once neither a row nor the frame points at it.
--
-- History starts with this migration: photos replaced before it were
-- deleted. Deleting a frame deletes its history and the images with it.
create table photo_history (
  id integer primary key autoincrement,
  frame_id integer not null references frames (id) on delete cascade,
  photo_key text not null,
  photo_content_type text not null,
  assigned_at text not null,
  removed_at text not null,
  crop_zoom real check (crop_zoom >= 1),
  crop_x real check (crop_x between -1 and 1),
  crop_y real check (crop_y between -1 and 1)
);

create index photo_history_by_frame on photo_history (frame_id, removed_at);
