# Remembers which record an id in an export became, so running an import again, or uploading more of the
# same export, finds what's already there instead of creating it twice.
class Import::Origin < ApplicationRecord
  belongs_to :record, polymorphic: true

  class << self
    def record_for(key)
      find_by(key: key)&.record
    end

    def remember(key, record)
      find_or_initialize_by(key: key).update!(record: record)
      record
    end
  end
end
