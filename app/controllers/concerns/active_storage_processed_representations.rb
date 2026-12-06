# The app makes the previews it links to, so a representation is served only once it was made. Making one on request
# would decode the original, however many pixels it has.
module ActiveStorageProcessedRepresentations
  # A preview is a frame and a variant of it, and the frame can be drawn without the variant
  def self.processed?(representation)
    if representation.is_a?(ActiveStorage::Preview)
      representation.processed? && representation.image.variant(representation.variation).processed?
    else
      representation.processed?
    end
  end

  private
    def set_representation
      representation = @blob.representation(params[:variation_key])

      if ActiveStorageProcessedRepresentations.processed?(representation)
        @representation = representation
      else
        head :not_found
      end
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      head :not_found
    end
end
