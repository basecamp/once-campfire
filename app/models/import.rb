class Import < ApplicationRecord
  STALLED_AFTER = 10.minutes

  belongs_to :creator, class_name: "User", default: -> { Current.user }

  has_one_attached :export

  enum :status, %i[ pending processing completed failed ], default: :pending

  validates :export, presence: true

  scope :running, -> { where(status: %i[ pending processing ], updated_at: STALLED_AFTER.ago..) }

  after_create_commit :process_later

  broadcasts_refreshes

  def process_later
    ImportJob.perform_later(self)
  end

  def retry_later
    if stopped?
      update!(status: :pending, failure: nil)
      process_later
    end
  end

  # An import that finds another running stays pending, and that one starts it when it's done
  def process
    if claim
      begin
        import
      ensure
        start_next
      end
    end
  end

  # A running import that stopped making progress, or a waiting one with nothing running ahead of it
  def stalled?
    if updated_at < STALLED_AFTER.ago
      processing? || (pending? && Import.processing.where(updated_at: STALLED_AFTER.ago..).none?)
    end
  end

  def stopped?
    failed? || stalled?
  end

  def stopped_reason
    if stalled?
      "stalled"
    else
      failure
    end
  end

  def rooms_found(count)
    update!(rooms_total: count)
  end

  def room_imported(room)
    room.update_column :updated_at, Time.current
    increment!(:rooms_imported)
    broadcast_refresh
  end

  def progressed
    if updated_at < 1.minute.ago
      touch
    end
  end

  private
    # Rails begins SQLite transactions immediate, so two jobs can't both check and claim. Other databases lock only
    # rows, so the jobs take turns on the account's.
    def claim
      transaction do
        Account.lock.sole
        reload

        if (pending? || stalled?) && Import.processing.where.not(id: id).where(updated_at: STALLED_AFTER.ago..).none?
          update!(status: :processing, failure: nil, rooms_imported: 0)
        end
      end
    end

    def start_next
      Import.pending.order(:created_at).first&.process_later
    end

    # With touching on, every message would touch its room and every boost its message. Each room is touched once, at its end.
    def import
      Current.set(user: creator) do
        Room.no_touching do
          Message.no_touching do
            export.open { |file| Import::Archive.open(file.path) { import_from it } }
          end
        end
      end

      completed!
      export.purge_later
    rescue Import::Unreadable
      update!(status: :failed, failure: "unreadable")
    rescue Import::TooLarge
      update!(status: :failed, failure: "too_large")
    rescue => error
      update!(status: :failed, failure: "crashed")
      raise error
    end

    def import_from(archive)
      if importer = [ Import::Slack, Import::Discord ].map { it.new(archive, import: self) }.find(&:readable?)
        update!(source: importer.class.name.demodulize.downcase)
        importer.import
      else
        raise Import::Unreadable, "This isn't a Slack or Discord export"
      end
    end
end
