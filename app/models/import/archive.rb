class Import::Archive
  MAX_FILE_SIZE = 512.megabytes
  HEAD_SIZE = 64.kilobytes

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

  def json(path)
    JSON.parse(read(path))
  rescue JSON::ParserError
    raise Import::Unreadable, "#{path} isn't valid JSON"
  end

  def read(path)
    entry = entries.fetch(path)

    if size_of(entry) > MAX_FILE_SIZE
      raise Import::TooLarge, "#{path} is larger than #{MAX_FILE_SIZE} bytes"
    else
      open_entry(entry) { it.read }
    end
  end

  def head(path)
    open_entry(entries.fetch(path)) { it.read(HEAD_SIZE) }.to_s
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

    def size_of(entry)
      if entry.is_a?(Zip::Entry)
        entry.size
      else
        File.size(entry)
      end
    end

    def open_entry(entry, &block)
      if entry.is_a?(Zip::Entry)
        entry.get_input_stream(&block)
      else
        File.open(entry, "rb", &block)
      end
    end
end
