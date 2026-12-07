-- The core queue writes the metadata column (JSON) for every row; an
-- existing queue needs the ALTER before its inserts carry it.
ALTER TABLE snails_queue_jobs ADD COLUMN metadata TEXT;
