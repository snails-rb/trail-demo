# The GET /logs query input. The form is the type and rule boundary for the
# request parameters: the page limit is an integer in the API range and the
# cursor is the stored timestamp format. The log API rejects a bad value with
# 400 rather than clamping it to a default.
class LogQueryForm < ApplicationForm
  LIMIT_MIN = 1
  LIMIT_MAX = 200
  BEFORE_PATTERN = /\A\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}(\.\d{1,6})?\z/

  attribute :limit, :integer, default: 50
  attribute :before, :string

  validates :limit, numericality: {
    only_integer: true,
    greater_than_or_equal_to: LIMIT_MIN,
    less_than_or_equal_to: LIMIT_MAX,
    message: "must be between #{LIMIT_MIN} and #{LIMIT_MAX}"
  }
  validates :before, format: {
    with: BEFORE_PATTERN,
    message: "must be a UTC timestamp"
  }, allow_blank: true

  # An empty cursor means the first page, the same as an absent key. A
  # whitespace-only value is blank by the same rule.
  def normalize
    write_attribute(:before, nil) if before.blank?
  end
end
