class PixelLimitValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, attached)
    if record.attachment_changes.key?(attribute.to_s) && attached.variable? && PixelLimit.exceeded_by?(attached.blob)
      record.errors.add attribute, "is too large or can't be read"
    end
  end
end
