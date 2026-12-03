# The rich text editor produces formatting that Rails' default Action Text
# sanitizer strips on render. The additions are declared once in
# ContentFilters, shared by every sanitization layer.
#
# Registered after initialization, because ContentFilters builds on filters that later files in this directory define.
Rails.application.config.after_initialize do
  ActiveSupport.on_load(:action_text_content) do
    defaults = Class.new.include(ActionText::ContentHelper).new

    ActionText::ContentHelper.allowed_tags =
      defaults.sanitizer_allowed_tags | ContentFilters::EDITOR_FORMATTING_TAGS
    ActionText::ContentHelper.allowed_attributes =
      defaults.sanitizer_allowed_attributes | ContentFilters::EDITOR_FORMATTING_ATTRIBUTES
  end
end
