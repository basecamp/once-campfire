# To analyze, preview or transcode a file, Rails copies it to a tempfile and computes its checksum, every time. On disk
# the file is already there, and its checksum was checked when it was uploaded, so read it where it is.
module DiskServiceOpenInPlace
  def open(key, **)
    return super unless block_given?
    raise ActiveStorage::FileNotFoundError unless exist?(key)

    File.open(path_for(key), "rb") { |file| yield file }
  end

  # Whoever has the file open keeps it as it was: one uploaded again under the same key is a new file
  def upload(key, ...)
    FileUtils.rm_f path_for(key)
    super
  end
end

ActiveSupport.on_load(:active_storage_blob) do
  require "active_storage/service/disk_service"
  ActiveStorage::Service::DiskService.prepend DiskServiceOpenInPlace
end
