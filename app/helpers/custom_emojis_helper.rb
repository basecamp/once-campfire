module CustomEmojisHelper
  SHORTCODE = /:([a-z0-9_+-]+):/

  ERROR_TRANSLATIONS = {
    name: { taken: :custom_emoji_name_taken, invalid: :custom_emoji_name_invalid, blank: :custom_emoji_name_invalid, too_long: :custom_emoji_name_invalid },
    image: { blank: :custom_emoji_image_type, wrong_type: :custom_emoji_image_type, too_large: :custom_emoji_image_too_large }
  }

  def custom_emoji_tag(custom_emoji, **options)
    image_tag rails_storage_redirect_path(custom_emoji.displayed_image, only_path: true), alt: custom_emoji.shortcode, title: custom_emoji.shortcode,
      class: "custom-emoji", loading: "lazy", **options
  end

  def with_custom_emoji(html)
    if html.match?(SHORTCODE) && custom_emoji_by_name.any?
      fragment = Nokogiri::HTML5.fragment(html)

      text_outside_code(fragment).each do |node|
        if node.text.match?(SHORTCODE)
          node.replace Nokogiri::HTML5.fragment(shortcodes_to_images(node.to_html))
        end
      end

      fragment.to_html(preserve_newline: true).html_safe
    else
      html
    end
  end

  def only_emoji?(text)
    if text.match?(SHORTCODE)
      remainder = text.gsub(SHORTCODE) { |shortcode| shortcode unless custom_emoji_by_name.key?($1) }.strip
      remainder.empty? || remainder.all_emoji?
    else
      text.all_emoji?
    end
  end

  def custom_emoji_error_translations(custom_emoji)
    custom_emoji.errors.map { ERROR_TRANSLATIONS.dig(it.attribute, it.type) }.uniq
  end

  def custom_emoji_version
    @custom_emoji_version ||= CustomEmoji.version
  end

  private
    def text_outside_code(fragment)
      nodes = []
      fragment.traverse { |node| nodes << node if node.text? && node.ancestors("code, pre").empty? }
      nodes
    end

    def shortcodes_to_images(text)
      text.gsub(SHORTCODE) do |shortcode|
        if custom_emoji = custom_emoji_by_name[$1]
          custom_emoji_tag(custom_emoji)
        else
          shortcode
        end
      end
    end

    def custom_emoji_by_name
      @custom_emoji_by_name ||= CustomEmoji.with_attached_image.index_by(&:name)
    end
end
