# Batch persistence shared by the app's storage models. A model supplies the
# form instances to upsert with its unique key, or its cutoff column and extra
# conditions for retention. The transaction, slice size, and cutoff format live
# here so the two storage models cannot drift.
#
# A model extends this module, so callers keep the model's own
# `insert_rows!`/`prune_before!` signature, and the model keeps the table
# policy (which form, which unique key, which retention column).
module StorageBatch
  DEFAULT_BATCH_SIZE = 500
  TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S"

  # Validate every form, map each to its stored row, then upsert the rows in
  # one transaction. The slice keeps one statement under SQLite's bind limit.
  # A validation failure raises before any row is written.
  def upsert_form_rows!(forms, unique_by:, batch_size: DEFAULT_BATCH_SIZE)
    if !forms.is_a?(Array)
      raise ArgumentError, "upsert_form_rows!: forms must be an Array"
    end
    if !unique_by.is_a?(Array) || unique_by.empty?
      raise ArgumentError, "upsert_form_rows!: unique_by must be a non-empty Array"
    end
    if !batch_size.is_a?(Integer) || batch_size < 1
      raise ArgumentError, "upsert_form_rows!: batch_size must be a positive Integer"
    end

    forms.each do |form|
      raise Sqlx::RecordInvalid, form unless form.valid?
    end

    stored = forms.map { |form| form.to_h }
    count = 0
    transaction do
      stored.each_slice(batch_size) do |batch|
        count += upsert_all!(batch, unique_by: unique_by)
      end
    end
    count
  end

  # Delete rows older than `before` in bounded batches, so a large delete
  # releases the SQLite write lock between statements. The caller supplies the
  # stored-time column and any extra condition (for example an account id);
  # the cutoff is always compared textually in the stored timestamp format.
  def delete_rows_before!(before, cutoff_column:, extra_where: nil, extra_binds: [], batch_size: DEFAULT_BATCH_SIZE)
    if !before.is_a?(Time)
      raise ArgumentError, "delete_rows_before!: before must be a Time"
    end
    if !cutoff_column.is_a?(String) || cutoff_column.empty?
      raise ArgumentError, "delete_rows_before!: cutoff_column must be a non-empty String"
    end
    if !extra_where.nil? && (!extra_where.is_a?(String) || extra_where.empty?)
      raise ArgumentError, "delete_rows_before!: extra_where must be nil or a non-empty String"
    end
    if !extra_binds.is_a?(Array)
      raise ArgumentError, "delete_rows_before!: extra_binds must be an Array"
    end
    if extra_where.nil? && !extra_binds.empty?
      raise ArgumentError, "delete_rows_before!: extra_binds needs extra_where"
    end
    if !batch_size.is_a?(Integer) || batch_size < 1
      raise ArgumentError, "delete_rows_before!: batch_size must be a positive Integer"
    end

    cutoff = before.utc.strftime(TIMESTAMP_FORMAT)
    where = ""
    binds = []
    if !extra_where.nil?
      where = extra_where + " AND "
      binds.concat(extra_binds)
    end
    where = where + cutoff_column + " < ?"
    binds << cutoff

    total = 0
    loop do
      deleted = write(
        "DELETE FROM " + table_name + " WHERE rowid IN (" +
        "SELECT rowid FROM " + table_name + " WHERE " + where + " LIMIT ?" +
        ") RETURNING rowid",
        binds + [ batch_size ]
      )
      total += deleted.length
      break if deleted.length < batch_size
    end
    total
  end

  private_constant :DEFAULT_BATCH_SIZE, :TIMESTAMP_FORMAT
end
