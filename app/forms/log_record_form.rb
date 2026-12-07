# One log row at the storage boundary. The log sink builds the row from a
# structured logger record; this form rejects malformed identities, times,
# and field bags before the write. The declared attribute types are the input
# contract: a wrong type is a type error, not a value to convert. Error
# messages and their order are the 422 response contract for any caller that
# feeds the form.
class LogRecordForm < Snails::Form
  attribute :account_id, :integer
  attribute :ts, :time
  attribute :service, :string
  attribute :host, :string
  attribute :pid, :integer
  attribute :level, :string
  attribute :event, :string
  attribute :request_id, :string
  attribute :trace_id, :string
  attribute :span_id, :string
  attribute :message, :string
  attribute :fields, :hash
  attribute :batch_id, :string
  attribute :seq, :integer
  attribute :schema_version, :integer

  LEVELS = %w[debug info warn error fatal].freeze

  SERVICE_NAME = /\A[a-z0-9][a-z0-9_-]{0,63}\z/
  HOST_NAME = /\A[a-z0-9][a-z0-9-]{0,63}\z/
  EVENT_NAME = /\A[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+\z/
  BATCH_ID = /\A[A-Za-z0-9._-]{1,64}\z/

  validates :account_id, presence: true
  validates :account_id, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :ts, presence: true
  validates :service, presence: true
  validates :host, presence: true
  validates :level, presence: true
  validates :event, presence: true
  validates :batch_id, presence: true
  validates :seq, presence: true
  validates :seq, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :service, format: { with: SERVICE_NAME }, allow_blank: true
  validates :host, format: { with: HOST_NAME }, allow_blank: true
  validates :level, inclusion: { in: LEVELS }, allow_blank: true
  validates :event, format: { with: EVENT_NAME }, allow_blank: true
  validates :batch_id, format: { with: BATCH_ID }, allow_blank: true
  validates :trace_id, format: { with: TraceSpan::TRACE_ID_PATTERN }, allow_blank: true
  validates :span_id, format: { with: TraceSpan::SPAN_ID_PATTERN }, allow_blank: true
  validates :schema_version, numericality: { only_integer: true, greater_than_or_equal_to: 1 }, allow_nil: true
  validates :pid, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validate :fields_are_flat

  # Normalize the transport row before validation: empty optional ids become
  # nil, the field bag defaults to an empty hash, and the schema version
  # defaults to 1. The type check has already rejected a value of the wrong
  # type, so this method does not convert one.
  def normalize
    write_attribute(:request_id, nil) if request_id == ""
    write_attribute(:trace_id, nil) if trace_id == ""
    write_attribute(:span_id, nil) if span_id == ""
    write_attribute(:fields, {}) if fields.nil?
    write_attribute(:schema_version, 1) if schema_version.nil?
  end

  def fields_are_flat
    return unless fields.is_a?(Hash)

    fields.each do |key, value|
      next if value.nil? || value == true || value == false || value.is_a?(String) || value.is_a?(Numeric)

      errors.add(:fields, "values must be scalars (#{key})")
    end
  end
end
