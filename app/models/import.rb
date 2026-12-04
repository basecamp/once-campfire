class Import < ApplicationRecord
  belongs_to :creator, class_name: "User", default: -> { Current.user }

  has_one_attached :export

  enum :status, %i[ pending processing completed failed ], default: :pending

  validates :export, presence: true

  after_create_commit :process_later

  broadcasts_refreshes

  def process_later
    ImportJob.perform_later(self)
  end

  def process
    processing!
    Current.set(user: creator) do
      export.open { |file| import_from Import::Archive.new(file.path) }
    end
    completed!
  rescue Import::Unreadable => error
    update!(status: :failed, error: error.message)
  rescue => error
    update!(status: :failed, error: "Something went wrong while importing")
    raise error
  end

  def rooms_found(count)
    update!(rooms_total: count)
  end

  def room_imported
    increment!(:rooms_imported)
    broadcast_refresh
  end

  private
    def import_from(archive)
      if importer = [ Import::Slack, Import::Discord ].map { it.new(archive, import: self) }.find(&:readable?)
        update!(source: importer.class.name.demodulize.downcase)
        importer.import
      else
        raise Import::Unreadable, "This isn't a Slack or Discord export"
      end
    end
end
