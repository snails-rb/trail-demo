# Loads every model under app/models/ — table-oriented Sqlx::Base classes.
# Recursive: a model may live under a namespace folder (e.g. snails/queue_job.rb).
# >>> snails generate
# scan: models/**/*
require_relative "../app/models/concerns/storage_batch"
require_relative "../app/models/log_record"
require_relative "../app/models/trace_span"
# <<< snails generate
