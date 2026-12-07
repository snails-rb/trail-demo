# One decoded span at the storage boundary. The OTLP decoder produces the
# row; this form rejects malformed identifiers, times, and attribute bags before
# the write. The declared attribute types are the input contract: a wrong type
# is a type error, not a value to convert. The error messages and their order
# are the 422 response contract.
class TraceSpanForm < Snails::Form
  attribute :trace_id, :string
  attribute :span_id, :string
  attribute :parent_span_id, :string
  attribute :service, :string
  attribute :host, :string
  attribute :name, :string
  attribute :kind, :string
  attribute :start_unix_nano, :integer
  attribute :end_unix_nano, :integer
  attribute :duration_nano, :integer
  attribute :status_code, :integer
  attribute :status_message, :string
  attribute :attributes, :hash
  attribute :events, :array
  attribute :resource, :hash
  attribute :links, :array
  attribute :received_at, :time

  validates :trace_id, presence: true
  validates :trace_id, format: { with: TraceSpan::TRACE_ID_PATTERN }, allow_blank: true
  validates :span_id, presence: true
  validates :span_id, format: { with: TraceSpan::SPAN_ID_PATTERN }, allow_blank: true
  validate :parent_span_id_is_an_id
  validates :service, presence: true
  validates :host, presence: true
  validates :name, presence: true
  validates :kind, presence: true
  validates :kind, inclusion: { in: TraceSpan::KIND_LABELS.values }, allow_blank: true
  validates :start_unix_nano, presence: true
  validates :start_unix_nano, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validate :end_is_a_time
  validate :status_code_is_known
  validate :attributes_are_flat
  validate :resource_is_flat
  validate :links_are_valid
  validate :events_are_valid

  # Normalize the decoded row before validation: a nil parent for the root, the
  # duration derived from the two timestamps, empty optional text to nil, the
  # bags to empty containers, and the storage time defaulted to now. The type
  # check has already rejected a value of the wrong type, so this method does
  # not convert one.
  def normalize
    write_attribute(:parent_span_id, nil) if parent_span_id == ""
    if start_unix_nano.is_a?(Integer) && end_unix_nano.is_a?(Integer)
      write_attribute(:duration_nano, end_unix_nano - start_unix_nano)
    else
      write_attribute(:duration_nano, nil)
    end
    write_attribute(:status_code, 0) if status_code.nil?
    write_attribute(:status_message, nil) if status_message == ""
    write_attribute(:attributes, {}) if attributes.nil?
    write_attribute(:events, []) if events.nil?
    write_attribute(:resource, {}) if resource.nil?
    write_attribute(:links, []) if links.nil?
    write_attribute(:received_at, Time.now.utc) if received_at.nil?
  end

  def parent_span_id_is_an_id
    return if parent_span_id.nil?
    return unless input_type_valid?(:parent_span_id)
    return if TraceSpan::SPAN_ID_PATTERN.match?(parent_span_id)

    errors.add(:parent_span_id, "must be 16 lowercase hex characters")
  end

  def end_is_a_time
    return if start_unix_nano.nil? || end_unix_nano.nil?
    return unless input_type_valid?(:start_unix_nano) && input_type_valid?(:end_unix_nano)
    return if end_unix_nano >= start_unix_nano

    errors.add(:end_unix_nano, "must be an integer at or after the start")
  end

  def status_code_is_known
    return if status_code.nil?
    return unless input_type_valid?(:status_code)
    return if TraceSpan::STATUS_LABELS.key?(status_code)

    errors.add(:status_code, "must be 0 (unset), 1 (ok), or 2 (error)")
  end

  def attributes_are_flat
    return unless input_type_valid?(:attributes)

    check_scalar_bag(:attributes, attributes)
  end

  def resource_is_flat
    return unless input_type_valid?(:resource)

    check_scalar_bag(:resource, resource)
  end

  def links_are_valid
    return unless input_type_valid?(:links)

    links.each do |link|
      unless link.is_a?(Hash)
        errors.add(:links, "entries must be objects")
        next
      end
      trace_id = link["trace_id"]
      span_id = link["span_id"]
      unless trace_id.is_a?(String) && TraceSpan::TRACE_ID_PATTERN.match?(trace_id)
        errors.add(:links, "trace ids must be 32 lowercase hex characters")
      end
      unless span_id.is_a?(String) && TraceSpan::SPAN_ID_PATTERN.match?(span_id)
        errors.add(:links, "span ids must be 16 lowercase hex characters")
      end
      check_scalar_bag(:links, link["attributes"])
    end
  end

  def events_are_valid
    return unless input_type_valid?(:events)

    events.each do |event|
      unless event.is_a?(Hash)
        errors.add(:events, "entries must be objects")
        next
      end
      name = event["name"]
      errors.add(:events, "names must be non-empty strings") unless name.is_a?(String) && !name.empty?
      time = event["timeUnixNano"]
      errors.add(:events, "times must be non-negative integers") unless time.is_a?(Integer) && time >= 0
      check_scalar_bag(:events, event["attributes"])
    end
  end

  def check_scalar_bag(name, bag)
    unless bag.is_a?(Hash)
      errors.add(name, "must be an object")
      return
    end

    bag.each do |key, value|
      unless key.is_a?(String)
        errors.add(name, "keys must be strings")
        next
      end
      next if value.nil? || value == true || value == false || value.is_a?(String) || value.is_a?(Numeric)

      errors.add(name, "values must be scalars (#{key})")
    end
  end
end
