# Active Storage disables unfuzzed libvips operations when it loads.
#
# To block more loaders we need to call `Vips.block` after Active Storage and image_processing set
# their defaults. Force the order of operations by autoloading the file now.
ActiveStorage::Transformers::Vips
Vips.block("VipsForeignLoadOpenslide", true) # prevent sqlite segfault in forked parallel workers

# Active Storage names the page to load, and given a loader option image_processing decodes the whole image into memory
# before it resizes it. A JPEG or a PNG has no pages: without the option, libvips resizes it as it reads it.
class ActiveStorage::Transformers::Vips
  RESIZED_AS_READ = %w[ VipsForeignLoadJpegFile VipsForeignLoadPngFile ]

  private
    def process(file, format:)
      if ::Vips.vips_foreign_find_load(file.path).in?(RESIZED_AS_READ)
        processor.source(file).convert(format).apply(operations).call
      else
        super
      end
    end
end

Rails.application.config.active_storage.variable_content_types -=
    %w[ image/bmp image/vnd.microsoft.icon image/vnd.adobe.photoshop ]
