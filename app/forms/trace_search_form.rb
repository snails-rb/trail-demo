# The GET /traces query input. The form is the type and rule boundary for the
# request parameters; TraceSearch turns a valid form into the time window, page
# boundary, and values the model reads.
class TraceSearchForm < ApplicationForm
  LIMIT_MIN = 1
  LIMIT_MAX = 200
  MAX_TEXT_LENGTH = 256
  MAX_DURATION_MS = 7 * 24 * 60 * 60 * 1000

  RANGE_SECONDS = {
    "15m" => 15 * 60,
    "1h" => 60 * 60,
    "24h" => 24 * 60 * 60,
    "7d" => 7 * 24 * 60 * 60
  }.freeze

  RANGE_VALUES = RANGE_SECONDS.keys.freeze
  STATUS_VALUES = TraceSpan::STATUS_LABELS.values.freeze
  ERROR_SCOPES = %w[root any].freeze

  attribute :range, :string
  attribute :service, :string
  attribute :operation, :string
  attribute :status, :string
  attribute :error_scope, :string
  attribute :min_duration_ms, :integer
  attribute :max_duration_ms, :integer
  attribute :limit, :integer, default: 50
  attribute :include_internal, :boolean, default: false
  attribute :cursor, :string

  validates :range, inclusion: { in: RANGE_VALUES, message: "must be 15m, 1h, 24h, or 7d" }, allow_blank: true
  validates :service, length: { maximum: MAX_TEXT_LENGTH, message: "is too long" }, allow_blank: true
  validates :operation, length: { maximum: MAX_TEXT_LENGTH, message: "is too long" }, allow_blank: true
  validates :status, inclusion: { in: STATUS_VALUES, message: "must be unset, ok, or error" }, allow_blank: true
  validates :error_scope, inclusion: { in: ERROR_SCOPES, message: "must be root or any" }, allow_blank: true
  validates :limit, numericality: {
    greater_than_or_equal_to: LIMIT_MIN,
    less_than_or_equal_to: LIMIT_MAX,
    message: "must be between #{LIMIT_MIN} and #{LIMIT_MAX}"
  }
  validates :min_duration_ms, numericality: {
    greater_than_or_equal_to: 0,
    message: "must be a non-negative integer"
  }, allow_nil: true
  validates :max_duration_ms, numericality: {
    greater_than_or_equal_to: 0,
    message: "must be a non-negative integer"
  }, allow_nil: true
  validates :max_duration_ms, numericality: {
    less_than_or_equal_to: MAX_DURATION_MS,
    message: "must be at most #{MAX_DURATION_MS} (7 days in milliseconds)"
  }, allow_nil: true

  validate :min_duration_at_most_max

  # An empty or whitespace-only optional query value means "not set", the same
  # as an absent key.
  def normalize
    write_attribute(:range, nil) if range.blank?
    write_attribute(:service, nil) if service.blank?
    write_attribute(:operation, nil) if operation.blank?
    write_attribute(:status, nil) if status.blank?
    write_attribute(:error_scope, nil) if error_scope.blank?
    write_attribute(:cursor, nil) if cursor.blank?
  end

  def min_duration_at_most_max
    return unless input_type_valid?(:min_duration_ms) && input_type_valid?(:max_duration_ms)
    return if min_duration_ms.nil? || max_duration_ms.nil?
    return if min_duration_ms <= max_duration_ms

    errors.add(:min_duration_ms, "must be less than or equal to max_duration_ms")
  end
end
