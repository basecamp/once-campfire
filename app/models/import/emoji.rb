# Slack names emoji the way emoji-datasource does: :+1:, :tada:, :thumbsup::skin-tone-3:
module Import::Emoji
  extend self

  SKIN_TONES = { "2" => "\u{1F3FB}", "3" => "\u{1F3FC}", "4" => "\u{1F3FD}", "5" => "\u{1F3FE}", "6" => "\u{1F3FF}" }

  def for(name)
    name, tone = name.delete(":").split("skin-tone-")

    if character = names[name]
      character + SKIN_TONES.fetch(tone.to_s, "")
    end
  end

  private
    def names
      @names ||= JSON.parse(Rails.root.join("vendor/emoji-datasource/names.json").read)
    end
end
