-- Spans can link to other spans; a job run links to its enqueue span.
ALTER TABLE trace_spans ADD COLUMN links TEXT NOT NULL DEFAULT '[]';
