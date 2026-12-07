# Loads every file under app/lib/ — shared modules and plain classes.
#
# First load group: nothing here may need a model at load time. The scan is
# recursive so subfolders load without editing this file.
# >>> snails generate
# scan: lib/**/*
require_relative "../app/lib/http_client"
require_relative "../app/lib/http_result"
require_relative "../app/lib/ingest_token"
require_relative "../app/lib/operator_token"
require_relative "../app/lib/session_token"
require_relative "../app/lib/trace_file_capture"
# <<< snails generate
