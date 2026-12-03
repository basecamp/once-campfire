# 0 means no limit. A value that isn't a size doesn't stop the app from booting, since that would take every room down
# over a typo. It's logged instead, and attachments have no size limit.
value = ENV["MAX_ATTACHMENT_SIZE"]
size = ByteSize.parse(value)

if value.present? && size.nil?
  Rails.logger.warn "MAX_ATTACHMENT_SIZE is #{value.inspect}, which isn't a size like 25MB, so attachments have no size limit"
end

Rails.application.config.x.max_attachment_size = size.to_i
