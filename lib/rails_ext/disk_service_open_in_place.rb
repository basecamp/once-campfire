# To analyze, preview or transcode a file, Rails copies it to a tempfile and computes its checksum, every time. On disk
# the file is already there, and its checksum was checked when it was uploaded, so read it where it is.
module DiskServiceOpenInPlace
  def open(key, **)
    return super unless block_given?

    file = open_stored(key)
    yield file
  ensure
    file&.close
  end

  # A file is put in place once it's whole and checked, so nobody opens half of one. When it's uploaded again under the
  # same key, whoever is reading the old one keeps it as it was.
  def upload(key, io, **)
    incoming = "#{key}.#{SecureRandom.hex(4)}"
    super(incoming, io, **)
    File.rename path_for(incoming), path_for(key)
  ensure
    FileUtils.rm_f path_for(incoming) if incoming
  end

  # With the uploads of it that are still on their way
  def delete(key)
    delete_prefixed "#{key}."
    super
  end

  private
    def open_stored(key)
      File.open(path_for(key), "rb")
    rescue Errno::ENOENT
      raise ActiveStorage::FileNotFoundError
    end
end

ActiveSupport.on_load(:active_storage_blob) do
  require "active_storage/service/disk_service"
  ActiveStorage::Service::DiskService.prepend DiskServiceOpenInPlace
end
