module MaxAttachmentSizeTestHelper
  def with_max_attachment_size(size)
    previous, Rails.configuration.x.max_attachment_size = Rails.configuration.x.max_attachment_size, size
    yield
  ensure
    Rails.configuration.x.max_attachment_size = previous
  end
end
