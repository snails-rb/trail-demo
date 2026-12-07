# Loads every form under app/forms/ — Snails::Form subclasses.
#
# Runs after the model group: a rule option may name a model constant at load
# time (`uniqueness: { model: User }`). The base form loads before the
# recursive sweep so subclasses never declare against a missing base. The
# scan recurses so a form under a namespace folder loads too.
# >>> snails generate
# scan: forms/**/application_form.rb
# scan: forms/**/*
require_relative "../app/forms/application_form"
require_relative "../app/forms/log_query_form"
require_relative "../app/forms/log_record_form"
require_relative "../app/forms/trace_search_form"
require_relative "../app/forms/trace_span_form"
# <<< snails generate
