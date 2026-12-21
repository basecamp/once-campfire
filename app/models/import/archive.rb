class Import::Archive
  MAX_FILE_SIZE = 512.megabytes
  HEAD_SIZE = 64.kilobytes
  PIECE_SIZE = 1.megabyte

  def self.open(path)
    archive = new(path)
    yield archive
  ensure
    archive.close
  end

  def initialize(path)
    @path = path
  end

  def json_paths
    @json_paths ||= entries.keys.grep(/\.json\z/i).sort
  end

  def exist?(path)
    entries.key?(path)
  end

  def size(path)
    entry = entries.fetch(path)

    if entry.is_a?(Zip::Entry)
      entry.size
    else
      File.size(entry)
    end
  end

  # Read a piece at a time, as a file can run to hundreds of megabytes, and takes several times that once parsed. The
  # block gets each value as soon as it's read, an object's keys too, and can return something smaller to keep.
  def json(path, &block)
    parser = JSON::ResumableParser.new(on_load: block)
    documents, bytes = [], 0

    open_entry(path) do |io|
      while piece = io.read(PIECE_SIZE)
        if size(path) > MAX_FILE_SIZE || (bytes += piece.bytesize) > MAX_FILE_SIZE
          raise Import::TooLarge, "#{path} is larger than #{MAX_FILE_SIZE} bytes"
        end

        parser << piece
        documents << parser.value if parser.parse
      end
    end

    if documents.size == 1 && parser.empty?
      documents.first
    else
      raise Import::Unreadable, "#{path} isn't a single, complete JSON"
    end
  rescue JSON::ParserError
    raise Import::Unreadable, "#{path} isn't valid JSON"
  end

  # A zip's sizes can lie, so reading stops just past the limit whatever the zip says
  def read(path)
    content = open_entry(path) { it.read(MAX_FILE_SIZE + 1) }.to_s

    if size(path) > MAX_FILE_SIZE || content.bytesize > MAX_FILE_SIZE
      raise Import::TooLarge, "#{path} is larger than #{MAX_FILE_SIZE} bytes"
    else
      content
    end
  end

  def head(path)
    open_entry(path) { it.read(HEAD_SIZE) }.to_s
  end

  def close
    @zip&.close
  end

  private
    def entries
      @entries ||= if zip?
        without_common_folder(zip.entries.select(&:file?).reject { hidden?(it.name) }.index_by(&:name))
      else
        { "export.json" => @path }
      end
    end

    def zip?
      File.open(@path, "rb") { it.read(4) } == "PK\x03\x04".b
    end

    def zip
      @zip ||= Zip::File.open(@path)
    rescue Zip::Error
      raise Import::Unreadable, "the zip is damaged"
    end

    # Archive Utility adds __MACOSX/ and ._ files, and Finder adds .DS_Store
    def hidden?(name)
      name.start_with?("__MACOSX/") || name.split("/").any? { it.start_with?(".") }
    end

    # Zipping an unzipped export again puts everything in a folder named after it
    def without_common_folder(entries)
      folders = entries.keys.map { it.split("/", 2) }

      if folders.all? { it.size == 2 } && folders.map(&:first).uniq.one?
        entries.transform_keys { it.split("/", 2).last }
      else
        entries
      end
    end

    def open_entry(path, &block)
      entry = entries.fetch(path)

      if entry.is_a?(Zip::Entry)
        entry.get_input_stream(&block)
      else
        File.open(entry, "rb", &block)
      end
    rescue Zip::Error, Zlib::Error
      raise Import::Unreadable, "#{path} is damaged or encrypted"
    end
end
