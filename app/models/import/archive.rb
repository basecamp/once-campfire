# A Slack export is a zip of JSON files. A Discord export is a JSON file per channel, uploaded alone or zipped.
class Import::Archive
  def initialize(path)
    @path = path
  end

  def json_paths
    if zip?
      zip.entries.select(&:file?).map(&:name).grep(/\.json\z/i).sort
    else
      [ "export.json" ]
    end
  end

  def json(path)
    if content = read(path)
      JSON.parse(content)
    end
  rescue JSON::ParserError
    raise Import::Unreadable, "#{path} isn't valid JSON"
  end

  def read(path)
    if zip?
      zip.find_entry(path)&.get_input_stream&.read
    elsif path == "export.json"
      File.read(@path)
    end
  end

  def exist?(path)
    zip? ? zip.find_entry(path).present? : path == "export.json"
  end

  private
    def zip?
      @zip.present? || File.open(@path, "rb") { it.read(4) } == "PK\x03\x04".b
    end

    def zip
      @zip ||= Zip::File.open(@path)
    end
end
