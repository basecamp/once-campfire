# Decoding a picture, or a video's frame, costs in proportion to its pixels, however small the file. The largest
# phone photos have 200 million.
module PixelLimit
  MAX_PIXELS = 250_000_000

  # Only a size the analyzer read counts. Before analysis, the size is whatever the uploader said, and without one, the
  # analyzer couldn't read the file's header, and a decoder wouldn't either.
  def self.exceeded_by?(blob)
    if blob.image? || blob.video?
      width, height = blob.metadata.values_at(:width, :height)
      !blob.analyzed? || width.nil? || height.nil? || width * height > MAX_PIXELS
    end
  end
end
