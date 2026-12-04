# Remembers which record an id in an export became, so running an import again, or uploading more of the
# same export, finds what's already there instead of creating it twice.
class Import::Origin < ApplicationRecord
  belongs_to :record, polymorphic: true

  class << self
    def record_for(key)
      find_by(key: key)&.record
    end

    # Creates the record and remembers it in one transaction, so an interrupted import can't leave a record
    # behind that a retry doesn't know about
    def find_or_create(key)
      if record = record_for(key)
        record
      else
        transaction do
          yield.tap { find_or_initialize_by(key: key).update!(record: it) }
        end
      end
    end
  end
end
