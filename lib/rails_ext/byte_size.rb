# Reads a size like 1048576, 314kb, 25MB or 1.5 GB. Units count in 1024s, like 25.megabytes.
module ByteSize
  UNITS = { "" => 1, "b" => 1, "kb" => 1.kilobyte, "mb" => 1.megabyte, "gb" => 1.gigabyte, "tb" => 1.terabyte }.freeze
  FORMAT = /\A(?<number>\d+(?:\.\d+)?)\s*(?<unit>[kmgt]?b)?\z/i

  def self.parse(value)
    if match = FORMAT.match(value.to_s.strip)
      number = match[:number].to_d
      bytes = (number * UNITS.fetch(match[:unit].to_s.downcase)).floor

      bytes if bytes.positive? || number.zero?
    end
  end
end
