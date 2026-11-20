ActiveSupport.on_load(:action_text_rich_text) do
  # Rails answers nil? by parsing the body, and asks every loaded rich text when
  # it preloads a collection it has already loaded. A stored body is never nil,
  # so answer for it without parsing: one that can't be parsed then fails where
  # it renders, not for the whole collection.
  def nil?
    body_before_type_cast.nil? && body.nil?
  end
end
